import { randomUUID } from 'node:crypto';
import { readFileSync } from 'node:fs';
import { readFile } from 'node:fs/promises';
import { dirname, join } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { Injectable, Logger, OnModuleInit } from '@nestjs/common';
import type { FaceResult, Human } from '@vladmandic/human';
import sharp, { type OutputInfo } from 'sharp';
import { prepareZXingModule, readBarcodes } from 'zxing-wasm/reader';
import { parseCccdQr } from './cccd-qr';
import {
  CompareFaceInput,
  CompareFaceResult,
  EkycProvider,
  VerifyIdentityInput,
  VerifyIdentityResult
} from './ekyc-provider.interface';

/** Điểm tối thiểu của cả hai mô hình chống giả (antispoof, liveness) để coi là người thật trước camera. */
const MIN_LIVE_SCORE = 0.5;

/** Lần đọc QR: ảnh gốc (tối đa 4000px), rồi phóng to — QR trên CCCD rất nhỏ, ảnh nhỏ thì đọc trượt. */
const QR_SIZES = [4000, 3200];

/**
 * Nhận diện ngay trên máy chủ bằng mô hình mã nguồn mở (@vladmandic/human, chạy WebAssembly):
 * đọc mã QR trên mặt trước CCCD, tìm khuôn mặt trên thẻ và ảnh chân dung, so độ giống, chấm điểm chống giả.
 * shortcut: chỉ một ảnh tĩnh, không bắt chớp mắt/quay đầu và chưa đọc mặt sau CCCD; độ chính xác ở mức demo —
 * thay bằng VNPT eKYC / FPT.AI khi đưa vào dùng thật.
 */
@Injectable()
export class LocalEkycProvider implements EkycProvider, OnModuleInit {
  readonly name = 'local';
  private readonly logger = new Logger(LocalEkycProvider.name);
  private human!: Human;
  // Một instance mô hình dùng chung: chạy lần lượt từng yêu cầu.
  private queue: Promise<unknown> = Promise.resolve();

  async onModuleInit(): Promise<void> {
    installFileFetch();
    // Nạp .wasm từ node_modules thay vì tải từ CDN.
    const zxingWasm = readFileSync(require.resolve('zxing-wasm/reader/zxing_reader.wasm'));
    await prepareZXingModule({
      overrides: { wasmBinary: new Uint8Array(zxingWasm).buffer },
      fireImmediately: true
    });
    const humanDir = dirname(require.resolve('@vladmandic/human'));
    const wasmDir = dirname(require.resolve('@tensorflow/tfjs-backend-wasm'));
    // eslint-disable-next-line @typescript-eslint/no-require-imports -- bản WebAssembly không nằm trong "exports" của gói
    const { Human: HumanClass } = require(join(humanDir, 'human.node-wasm.js')) as typeof import('@vladmandic/human');
    this.human = new HumanClass({
      backend: 'wasm',
      wasmPath: `${pathToFileURL(wasmDir).href}/`,
      modelBasePath: `${pathToFileURL(join(humanDir, '..', 'models')).href}/`,
      debug: false,
      filter: { enabled: false },
      face: {
        enabled: true,
        detector: { maxDetected: 5, rotation: true, minConfidence: 0.5 },
        mesh: { enabled: true },
        iris: { enabled: false },
        description: { enabled: true },
        emotion: { enabled: false },
        antispoof: { enabled: true },
        liveness: { enabled: true }
      },
      body: { enabled: false },
      hand: { enabled: false },
      object: { enabled: false },
      gesture: { enabled: false },
      segmentation: { enabled: false }
    });
    await this.human.load();
  }

  verifyIdentity({ cccdFront, selfie }: VerifyIdentityInput): Promise<VerifyIdentityResult> {
    return this.serial(async () => {
      const qr = await readQr(cccdFront);
      const document = qr ? parseCccdQr(qr) : null;
      const card = largest(await this.faces(cccdFront));
      const face = largest(await this.faces(selfie));
      const result = { providerRef: `local-${randomUUID()}`, document, ...this.score(card, face) };
      this.logger.log(
        `verify: qr=${qr ? (document ? 'ok' : 'không phải CCCD') : 'không thấy'} mặt thẻ=${!!card} mặt chân dung=${!!face} ` +
          `khớp=${result.faceMatchScore.toFixed(3)} thật=${result.livenessScore.toFixed(3)}`
      );
      return result;
    });
  }

  compareFace({ reference, selfie }: CompareFaceInput): Promise<CompareFaceResult> {
    return this.serial(async () => {
      const result = {
        providerRef: `local-${randomUUID()}`,
        ...this.score(largest(await this.faces(reference)), largest(await this.faces(selfie)))
      };
      this.logger.log(`compare: khớp=${result.faceMatchScore.toFixed(3)} thật=${result.livenessScore.toFixed(3)}`);
      return result;
    });
  }

  /** `reference`: mặt trên CCCD hoặc ảnh chân dung đã lưu; `face`: mặt vừa chụp, được chấm chống giả. */
  private score(reference: FaceResult | undefined, face: FaceResult | undefined) {
    const livenessScore = face ? Math.min(face.real ?? 0, face.live ?? 0) : 0;
    const faceMatchScore =
      reference?.embedding?.length && face?.embedding?.length
        ? this.human.match.similarity(reference.embedding, face.embedding)
        : 0;
    return { isLive: livenessScore >= MIN_LIVE_SCORE, livenessScore, faceMatchScore };
  }

  private async faces(image: Buffer): Promise<FaceResult[]> {
    let decoded: { data: Buffer; info: OutputInfo };
    try {
      decoded = await sharp(image)
        .rotate()
        .resize({ width: 1280, height: 1280, fit: 'inside', withoutEnlargement: true })
        .removeAlpha()
        .raw()
        .toBuffer({ resolveWithObject: true });
    } catch {
      return []; // không phải ảnh
    }
    const { data, info } = decoded;
    // Phải dùng bản tfjs gói kèm trong human (gõ kiểu `any`), tensor của bản tfjs khác không chạy được.
    const tf = this.human.tf as typeof import('@tensorflow/tfjs-core');
    const tensor = tf.tensor(new Int32Array(data), [1, info.height, info.width, 3], 'int32');
    try {
      return (await this.human.detect(tensor)).face;
    } finally {
      tf.dispose(tensor);
    }
  }

  private serial<T>(task: () => Promise<T>): Promise<T> {
    const run = this.queue.then(task, task);
    this.queue = run.catch(() => undefined);
    return run;
  }
}

function largest(faces: FaceResult[]): FaceResult | undefined {
  return [...faces].sort((a, b) => b.box[2] * b.box[3] - a.box[2] * a.box[3])[0];
}

async function readQr(image: Buffer): Promise<string | null> {
  for (const [i, size] of QR_SIZES.entries()) {
    let decoded: { data: Buffer; info: OutputInfo };
    try {
      decoded = await sharp(image)
        .rotate()
        .resize({ width: size, height: size, fit: 'inside', withoutEnlargement: i === 0 })
        .ensureAlpha()
        .raw()
        .toBuffer({ resolveWithObject: true });
    } catch {
      return null; // không phải ảnh
    }
    const { data, info } = decoded;
    const found = await readBarcodes(
      { data: new Uint8ClampedArray(data), width: info.width, height: info.height, colorSpace: 'srgb' },
      { formats: ['QRCode'], tryHarder: true, maxNumberOfSymbols: 1 }
    );
    const qr = found.find((r) => r.isValid);
    if (qr) return qr.text;
  }
  return null;
}

/** fetch của Node không đọc được file://, mà mô hình và file .wasm được nạp qua fetch. */
function installFileFetch(): void {
  const realFetch = globalThis.fetch;
  if ((realFetch as { fileAware?: boolean }).fileAware) return;
  const fileFetch = async (input: string | URL | Request, init?: RequestInit): Promise<Response> => {
    const url = typeof input === 'string' ? input : input instanceof URL ? input.href : input.url;
    if (!url.startsWith('file://')) return realFetch(input, init);
    const type = url.endsWith('.json')
      ? 'application/json'
      : url.endsWith('.wasm')
        ? 'application/wasm'
        : 'application/octet-stream';
    return new Response(await readFile(fileURLToPath(url)), { headers: { 'content-type': type } });
  };
  globalThis.fetch = Object.assign(fileFetch, { fileAware: true });
}
