import {
  ChannelAdapter,
  ChannelSendItem,
  ChannelSendResult
} from 'src/modules/notifications/channels/channel-adapter.interface';

type Verdict = Pick<ChannelSendResult, 'outcome'> & Partial<Pick<ChannelSendResult, 'error' | 'deadTargets'>>;

/** Adapter giả cho test: ghi lại mọi lần gọi, quyết định kết quả từng delivery bằng `decide`. */
export class FakeChannelAdapter implements ChannelAdapter {
  readonly calls: ChannelSendItem[][] = [];
  ready = true;

  constructor(
    readonly key = 'PUSH',
    public decide: (item: ChannelSendItem) => Verdict = () => ({ outcome: 'SENT' })
  ) {}

  isReady(): boolean {
    return this.ready;
  }

  send(items: ChannelSendItem[]): Promise<ChannelSendResult[]> {
    this.calls.push(items);
    return Promise.resolve(
      items.map((item) => {
        const verdict = this.decide(item);
        return {
          deliveryId: item.deliveryId,
          outcome: verdict.outcome,
          error: verdict.error ?? null,
          deadTargets: verdict.deadTargets ?? []
        };
      })
    );
  }

  /** Tổng số delivery đã được đưa cho adapter, qua mọi lần gọi. */
  get sentItemCount(): number {
    return this.calls.reduce((total, call) => total + call.length, 0);
  }
}
