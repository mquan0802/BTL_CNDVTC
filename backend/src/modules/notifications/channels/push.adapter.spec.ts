import { ChannelSendItem } from './channel-adapter.interface';
import { PushAdapter } from './push.adapter';

jest.mock('src/config/env', () => ({ env: { firebase: { serviceAccountJson: '' } } }));

const item = (deliveryId: string, targets: string[]): ChannelSendItem => ({
  deliveryId,
  userId: 'user-1',
  title: 'Tiêu đề',
  body: 'Nội dung',
  data: { groupId: 'g1' },
  ttlMs: 60_000,
  targets
});

type FakeResponse = { success: boolean; error?: { code: string } };

/** Dựng adapter rồi cắm messaging giả vào — không cần credential Firebase thật. */
function adapterWith(decide: (token: string) => FakeResponse) {
  const sendEach = jest.fn((messages: { token: string }[]) =>
    Promise.resolve({ responses: messages.map((m) => decide(m.token)) })
  );
  const adapter = new PushAdapter();
  (adapter as unknown as { messaging: unknown }).messaging = { sendEach };
  return { adapter, sendEach };
}

describe('PushAdapter', () => {
  it('thiếu credential → không sẵn sàng và KHÔNG ném lỗi lúc khởi tạo (QĐ-11)', () => {
    expect(new PushAdapter().isReady()).toBe(false);
  });

  it('một delivery không có token → PERMANENT NO_TOKEN, không gọi FCM', async () => {
    const { adapter, sendEach } = adapterWith(() => ({ success: true }));

    const [result] = await adapter.send([item('d1', [])]);

    expect(result).toEqual({ deliveryId: 'd1', outcome: 'PERMANENT', error: 'NO_TOKEN', deadTargets: [] });
    expect(sendEach).not.toHaveBeenCalled();
  });

  it('gom mọi (delivery, token) vào các lệnh sendEach tối đa 500 tin', async () => {
    const { adapter, sendEach } = adapterWith(() => ({ success: true }));
    const tokens = (prefix: string, n: number) => Array.from({ length: n }, (_, i) => `${prefix}-${i}`);

    const results = await adapter.send([item('d1', tokens('a', 700)), item('d2', tokens('b', 500))]);

    expect(sendEach.mock.calls.map(([messages]) => messages.length)).toEqual([500, 500, 200]);
    expect(results.map((r) => r.outcome)).toEqual(['SENT', 'SENT']);
  });

  it('khai ttl (mili-giây) và dữ liệu deep link vào từng tin', async () => {
    const { adapter, sendEach } = adapterWith(() => ({ success: true }));

    await adapter.send([item('d1', ['tok-1'])]);

    expect(sendEach.mock.calls[0][0][0]).toMatchObject({
      token: 'tok-1',
      notification: { title: 'Tiêu đề', body: 'Nội dung' },
      data: { groupId: 'g1' },
      android: { ttl: 60_000 }
    });
  });

  it('map kết quả từng token về đúng delivery và trả token chết để dọn', async () => {
    const { adapter } = adapterWith((token) =>
      token === 'dead'
        ? { success: false, error: { code: 'messaging/registration-token-not-registered' } }
        : { success: true }
    );

    const results = await adapter.send([item('d1', ['good', 'dead']), item('d2', ['dead2'])]);

    expect(results[0]).toEqual({ deliveryId: 'd1', outcome: 'SENT', error: null, deadTargets: ['dead'] });
    expect(results[1]).toMatchObject({ deliveryId: 'd2', outcome: 'SENT' });
  });

  it('sendEach ném lỗi cả lệnh (không mã) → mọi delivery trong lệnh đó là TRANSIENT, không ném ra ngoài', async () => {
    const adapter = new PushAdapter();
    (adapter as unknown as { messaging: unknown }).messaging = {
      sendEach: jest.fn().mockRejectedValue(new Error('ECONNRESET'))
    };

    const results = await adapter.send([item('d1', ['t1']), item('d2', ['t2'])]);

    expect(results.map((r) => r.outcome)).toEqual(['TRANSIENT', 'TRANSIENT']);
  });

  it('lỗi của mình (credential sai) → PERMANENT, KHÔNG xoá token nào', async () => {
    const { adapter } = adapterWith(() => ({ success: false, error: { code: 'messaging/mismatched-credential' } }));

    const [result] = await adapter.send([item('d1', ['t1', 't2'])]);

    expect(result).toEqual({
      deliveryId: 'd1',
      outcome: 'PERMANENT',
      error: 'messaging/mismatched-credential',
      deadTargets: []
    });
  });

  describe('sendToTokens', () => {
    const msg = (token: string) => ({
      token,
      title: 'T',
      body: 'B',
      data: { notificationId: `n-${token}` },
      ttlMs: 60_000
    });

    it('cắt ≤500 tin/lệnh và cộng số thành công', async () => {
      const { adapter, sendEach } = adapterWith(() => ({ success: true }));

      const result = await adapter.sendToTokens(Array.from({ length: 1200 }, (_, i) => msg(`t${i}`)));

      expect(sendEach.mock.calls.map(([messages]) => messages.length)).toEqual([500, 500, 200]);
      expect(result).toEqual({ success: 1200, failure: 0, deadTokens: [], errorCodes: new Map() });
    });

    it('mỗi tin mang data riêng và ttl', async () => {
      const { adapter, sendEach } = adapterWith(() => ({ success: true }));

      await adapter.sendToTokens([msg('a')]);

      expect(sendEach.mock.calls[0][0][0]).toEqual({
        token: 'a',
        notification: { title: 'T', body: 'B' },
        data: { notificationId: 'n-a' },
        android: { ttl: 60_000, priority: 'high' }
      });
    });

    it('token chết vào deadTokens; lỗi khác gộp theo mã; cả hai đều tính failure', async () => {
      const { adapter } = adapterWith((token) =>
        token === 'dead'
          ? { success: false, error: { code: 'messaging/registration-token-not-registered' } }
          : token.startsWith('bad')
            ? { success: false, error: { code: 'messaging/mismatched-credential' } }
            : { success: true }
      );

      const result = await adapter.sendToTokens([msg('ok'), msg('dead'), msg('bad1'), msg('bad2')]);

      expect(result.success).toBe(1);
      expect(result.failure).toBe(3);
      expect(result.deadTokens).toEqual(['dead']);
      expect(result.errorCodes).toEqual(new Map([['messaging/mismatched-credential', 2]]));
    });

    it('cả lệnh ném lỗi không mã → cả lô tính failure dưới mã NETWORK, không ném ra ngoài', async () => {
      const { adapter, sendEach } = adapterWith(() => ({ success: true }));
      sendEach.mockRejectedValueOnce(new Error('ECONNRESET'));

      const result = await adapter.sendToTokens([msg('a'), msg('b')]);

      expect(result).toEqual({ success: 0, failure: 2, deadTokens: [], errorCodes: new Map([['NETWORK', 2]]) });
    });
  });
});
