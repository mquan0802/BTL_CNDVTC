import { CREDIT_PATTERN, creditText, DEBIT_PATTERN, debitText } from 'src/test-support/bank-samples';
import { captureAmount, findReferenceCode, parseBankNotification } from './bank-rule-parser';

const MB = { creditAmountPattern: CREDIT_PATTERN, debitAmountPattern: DEBIT_PATTERN };

describe('parseBankNotification', () => {
  it('bắt đúng số tiền giao dịch 2000, KHÔNG phải số dư 5.230.000 (Mục 2.1.5)', () => {
    expect(parseBankNotification(creditText(), [MB])).toEqual({
      direction: 'CREDIT',
      amount: 2000n,
      refCode: 'BTL7K3M4X'
    });
  });

  it('thông báo trừ tiền không khớp mẫu tiền vào, mà khớp mẫu tiền ra (Mục 9.2)', () => {
    expect(parseBankNotification(debitText(), [MB])).toEqual({
      direction: 'DEBIT',
      amount: 2000n,
      refCode: 'BTL7K3M4X'
    });
  });

  it('quy tắc chưa có mẫu tiền ra thì thông báo trừ tiền không parse được', () => {
    expect(
      parseBankNotification(debitText(), [{ creditAmountPattern: CREDIT_PATTERN, debitAmountPattern: null }])
    ).toBeNull();
  });

  it('thiếu mã tham chiếu thì thất bại dù số tiền khớp', () => {
    expect(parseBankNotification(creditText('chuyen tien'), [MB])).toBeNull();
  });

  it('dấu phân cách "." và "," cho cùng một số', () => {
    expect(parseBankNotification('GD: +2.000 VND ND: BTL7K3M4X', [MB])?.amount).toBe(2000n);
    expect(parseBankNotification('GD: +2,000 VND ND: BTL7K3M4X', [MB])?.amount).toBe(2000n);
  });

  it('mã tham chiếu nằm ở bất kỳ đâu trong nội dung (Phụ lục C)', () => {
    expect(parseBankNotification('GD: +2,000VND ND: NGUYEN VAN A chuyen tien BTL7K3M4X', [MB])?.refCode).toBe(
      'BTL7K3M4X'
    );
  });

  it('thử lần lượt các quy tắc cùng gói (kênh SMS dùng chung app tin nhắn)', () => {
    const other = { creditAmountPattern: String.raw`So tien: \+([\d.,]+)d`, debitAmountPattern: null };
    expect(parseBankNotification(creditText(), [other, MB])?.direction).toBe('CREDIT');
  });

  it('không có quy tắc nào thì thất bại', () => {
    expect(parseBankNotification(creditText(), [])).toBeNull();
  });
});

describe('captureAmount', () => {
  it('số 0 hoặc phần bắt được không phải số thì null', () => {
    expect(captureAmount(CREDIT_PATTERN, '+0VND')).toBeNull();
    expect(captureAmount(String.raw`\+(\w+)VND`, '+abcVND')).toBeNull();
  });
});

describe('findReferenceCode', () => {
  it('bỏ qua mã chứa chữ L (không thuộc Crockford Base32) và mã dính liền chữ khác', () => {
    expect(findReferenceCode('ND: BTL7K3L4X')).toBeNull();
    expect(findReferenceCode('ND: XBTL7K3M4X')).toBeNull();
  });
});
