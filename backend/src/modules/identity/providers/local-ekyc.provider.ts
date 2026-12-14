import { randomUUID } from 'node:crypto';
import { readFileSync } from 'node:fs';
import { readFile } from 'node:fs/promises';
import { dirname, join } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { Injectable, Logger, OnModuleInit } from '@nestjs/common';
import type { FaceResult, Human } from '@vladmandic/human';
import type * as FaceApiModule from '@vladmandic/face-api';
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

type FaceApi = typeof FaceApiModule;
type FaceApiFace = FaceApiModule.WithFaceDescriptor<
  FaceApiModule.WithFaceLandmarks<{ detection: FaceApiModule.FaceDetection }>
>;

/** Điểm tối thiểu của cả hai mô hình chống giả (antispoof, liveness) để coi là người thật trước camera. */
const MIN_LIVE_SCORE = 0.5;

/** Lần đọc QR: ảnh gốc (tối đa 4000px), rồi phóng to — QR trên CCCD rất nhỏ, ảnh nhỏ thì đọc trượt. */
const QR_SIZES = [4000, 3200];

/** Ảnh đã giải mã thành điểm ảnh RGB, dùng chung cho hai bộ mô hình. */
type Pixels = { data: Buffer; info: OutputInfo };

/**
 * Nhận diện ngay trên máy chủ bằng mô hình mã nguồn mở chạy WebAssembly: đọc mã QR trên mặt trước CCCD;
 * @vladmandic/human tìm mặt trên ảnh chân dung và chấm chống giả; @vladmandic/face-api (ResNet kiểu dlib)
 * so khuôn mặt — mô hình faceres của human không phân biệt được người (người khác 0.50–0.54, chính chủ 0.51).
 * shortcut: chỉ một ảnh tĩnh, không bắt chớp mắt/quay đầu và chưa đọc mặt sau CCCD; độ chính xác ở mức demo —
 * thay bằng VNPT eKYC / FPT.AI khi đưa vào dùng thật.
 */
@Injectable()
export class LocalEkycProvider implements EkycProvider, OnModuleInit {
  readonly name = 'local';
  private readonly logger = new Logger(LocalEkycProvider.name);
  private human!: Human;
  private faceApi!: FaceApi;
  private tf!: typeof import('@tensorflow/tfjs');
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
        description: { enabled: false },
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

    // face-api chạy trên gói @tensorflow/tfjs cài riêng.
    // eslint-disable-next-line @typescript-eslint/no-require-imports -- nạp lúc khởi động, chỉ khi dùng eKYC 'local'
    this.tf = require('@tensorflow/tfjs') as typeof import('@tensorflow/tfjs');
    // eslint-disable-next-line @typescript-eslint/no-require-imports -- bản WebAssembly không nằm trong "exports" của gói
    const tfWasm = require('@tensorflow/tfjs-backend-wasm') as typeof import('@tensorflow/tfjs-backend-wasm');
    tfWasm.setWasmPaths(`${pathToFileURL(wasmDir).href}/`, true);
    // eslint-disable-next-line @typescript-eslint/no-require-imports -- như trên
    this.faceApi = require('@vladmandic/face-api/dist/face-api.node-wasm.js') as FaceApi;
    await this.tf.setBackend('wasm');
    await this.tf.ready();
    const faceApiModels = join(dirname(require.resolve('@vladmandic/face-api/package.json')), 'model');
    await this.faceApi.nets.ssdMobilenetv1.loadFromDisk(faceApiModels);
    await this.faceApi.nets.faceLandmark68Net.loadFromDisk(faceApiModels);
    await this.faceApi.nets.faceRecognitionNet.loadFromDisk(faceApiModels);
  }

  verifyIdentity({ cccdFront, selfie }: VerifyIdentityInput): Promise<VerifyIdentityResult> {
    return this.serial(async () => {
      const qr = await readQr(cccdFront);
      const document = qr ? parseCccdQr(qr) : null;
      const card = await this.cardFace(cccdFront);
      const shot = await decode(selfie);
      const face = await this.liveFace(shot);
      const own = await this.detect(shot);
      const result = {
        providerRef: `local-${randomUUID()}`,
        document,
        ...this.score(card?.descriptor, face, own?.descriptor)
      };
      this.logger.log(
        `verify: qr=${qr ? (document ? 'ok' : 'không phải CCCD') : 'không thấy'} ` +
          `mặt thẻ=${card ? `${Math.round(card.detection.box.width)}px xoay ${card.turn}° tin ${card.detection.score.toFixed(2)}` : 'không'} ` +
          `mặt chân dung=${own ? `${Math.round(own.detection.box.width)}px` : 'không'} ` +
          `khớp=${result.faceMatchScore.toFixed(3)} thật=${result.livenessScore.toFixed(3)}`
      );
      return result;
    });
  }

  compareFace({ reference, selfie }: CompareFaceInput): Promise<CompareFaceResult> {
    return this.serial(async () => {
      const shot = await decode(selfie);
      const result = {
        providerRef: `local-${randomUUID()}`,
        ...this.score(
          (await this.detect(await decode(reference)))?.descriptor,
          await this.liveFace(shot),
          (await this.detect(shot))?.descriptor
        )
      };
      this.logger.log(`compare: khớp=${result.faceMatchScore.toFixed(3)} thật=${result.livenessScore.toFixed(3)}`);
      return result;
    });
  }

  /**
   * `reference`: đặc trưng mặt trên CCCD hoặc ảnh chân dung đã lưu; `face` / `descriptor`: mặt vừa chụp.
   * Điểm khớp = 1 − khoảng cách Euclid giữa hai đặc trưng (face-api coi cùng người khi khoảng cách < 0.6).
   */
  private score(
    reference: Float32Array | undefined,
    face: FaceResult | undefined,
    descriptor: Float32Array | undefined
  ) {
    const livenessScore = face ? Math.min(face.real ?? 0, face.live ?? 0) : 0;
    const faceMatchScore =
      reference && descriptor ? Math.max(0, 1 - this.faceApi.euclideanDistance(reference, descriptor)) : 0;
    return { isLive: livenessScore >= MIN_LIVE_SCORE, livenessScore, faceMatchScore };
  }

  /** Mặt lớn nhất theo human, để lấy điểm chống giả. */
  private async liveFace(pixels: Pixels | null): Promise<FaceResult | undefined> {
    if (!pixels) return undefined;
    // Phải dùng bản tfjs gói kèm trong human (gõ kiểu `any`), tensor của bản tfjs khác không chạy được.
    const tf = this.human.tf as typeof import('@tensorflow/tfjs-core');
    const tensor = tf.tensor(new Int32Array(pixels.data), [1, pixels.info.height, pixels.info.width, 3], 'int32');
    try {
      return largest((await this.human.detect(tensor)).face);
    } finally {
      tf.dispose(tensor);
    }
  }

  /**
   * Mặt trên ảnh CCCD. Ảnh thẻ hay bị chụp nằm ngang hoặc ngược mà face-api không tự xoay (mặt nghiêng cho đặc
   * trưng sai, chính chủ chỉ được ~0.19), nên thử cả 4 hướng và lấy hướng nhận ra mặt chắc chắn nhất.
   */
  private async cardFace(image: Buffer) {
    const pixels = await decode(image);
    if (!pixels) return undefined;
    let best: (FaceApiFace & { turn: number }) | undefined;
    for (const angle of [0, 90, 180, 270]) {
      const found = await this.detect(angle ? await rotate(pixels, angle) : pixels);
      if (found && (!best || found.detection.score > best.detection.score)) best = { ...found, turn: angle };
    }
    return best;
  }

  /** Mặt lớn nhất theo face-api, kèm đặc trưng 128 chiều; không thấy mặt thì `undefined`. */
  private async detect(pixels: Pixels | null): Promise<FaceApiFace | undefined> {
    if (!pixels) return undefined;
    const tensor = this.faceApi.tf.tensor3d(
      new Int32Array(pixels.data),
      [pixels.info.height, pixels.info.width, 3],
      'int32'
    );
    try {
      const found = await this.faceApi
        .detectAllFaces(tensor, new this.faceApi.SsdMobilenetv1Options({ minConfidence: 0.5 }))
        .withFaceLandmarks()
        .withFaceDescriptors();
      const area = (f: (typeof found)[number]) => f.detection.box.width * f.detection.box.height;
      return found.sort((a, b) => area(b) - area(a))[0];
    } finally {
      tensor.dispose();
    }
  }

  private serial<T>(task: () => Promise<T>): Promise<T> {
    const run = this.queue.then(task, task);
    this.queue = run.catch(() => undefined);
    return run;
  }
}

async function decode(image: Buffer): Promise<Pixels | null> {
  try {
    return await sharp(image)
      .rotate()
      .resize({ width: 1280, height: 1280, fit: 'inside', withoutEnlargement: true })
      .removeAlpha()
      .raw()
      .toBuffer({ resolveWithObject: true });
  } catch {
    return null; // không phải ảnh
  }
}

async function rotate(pixels: Pixels, angle: number): Promise<Pixels> {
  const { width, height, channels } = pixels.info;
  return sharp(pixels.data, { raw: { width, height, channels } })
    .rotate(angle)
    .raw()
    .toBuffer({ resolveWithObject: true });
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
