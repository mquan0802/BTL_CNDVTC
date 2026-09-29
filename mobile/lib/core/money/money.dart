class SplitValidationError implements Exception {
  final String message;
  SplitValidationError(this.message);

  @override
  String toString() => 'SplitValidationError: $message';
}

/// Kiểu SplitInput dưới dạng sealed class
sealed class SplitInput {
  const SplitInput();
}

final class EqualSplit extends SplitInput {
  final List<String> participants;
  const EqualSplit(this.participants);
}

final class ExactSplit extends SplitInput {
  final Map<String, String> amounts;
  const ExactSplit(this.amounts);
}

final class PercentageSplit extends SplitInput {
  final Map<String, double> percents;
  const PercentageSplit(this.percents);
}

final class SharesSplit extends SplitInput {
  final Map<String, int> shares;
  const SharesSplit(this.shares);
}

/// Xác thực chuỗi chuẩn hóa (Mục 6.6)
bool isValidMoneyString(String raw, {bool allowNegative = false}) {
  if (raw.isEmpty || raw == '-0') return false;

  RegExp pattern;
  if (allowNegative) {
    pattern = RegExp(r'^(0|-?[1-9]\d*)$');
  } else {
    pattern = RegExp(r'^(0|[1-9]\d*)$');
  }

  return pattern.hasMatch(raw);
}

/// Xác thực và parse BigInt
BigInt parseMoney(String raw, {bool allowNegative = false}) {
  if (!isValidMoneyString(raw, allowNegative: allowNegative)) {
    throw FormatException('Chuỗi tiền không chuẩn hóa hoặc không hợp lệ: "$raw"');
  }
  return BigInt.parse(raw);
}

/// Formatting BigInt về String
String formatMoney(BigInt value) {
  return value.toString();
}

/// QT-04: phần dư dồn cho payerId. Khi payerId không nằm trong danh sách chia (trả
/// hộ), payerId không có phần chia nào — dồn phần dư cho người **đầu tiên** trong
/// danh sách chia (cố định theo thứ tự dữ liệu gửi lên, không phải ngẫu nhiên). Người
/// nhận trong trường hợp này không hề trả tiền, nên giao diện hiển thị khoản chi
/// **phải** chú thích rõ khoản 1 đồng chênh lệch này để tránh gây hiểu lầm.
void _applyRemainder(Map<String, BigInt> result, String payerId, BigInt remainder) {
  if (remainder == BigInt.zero) return;
  final recipient = result.containsKey(payerId) ? payerId : result.keys.first;
  result[recipient] = (result[recipient] ?? BigInt.zero) + remainder;
}

/// Tính toán phần chia của các thành viên
Map<String, String> computeShares(
  String totalStr,
  String payerId,
  SplitInput input,
) {
  final total = parseMoney(totalStr);
  if (total < BigInt.zero) {
    throw SplitValidationError('Tổng số tiền không được âm');
  }

  final Map<String, BigInt> result = {};

  switch (input) {
    case EqualSplit(:final participants):
      if (participants.isEmpty) {
        throw SplitValidationError('Danh sách người tham gia không được rỗng');
      }
      final count = BigInt.from(participants.length);
      final baseShare = total ~/ count;
      final remainder = total % count;

      for (final p in participants) {
        result[p] = baseShare;
      }

      _applyRemainder(result, payerId, remainder);

    case ExactSplit(:final amounts):
      var sum = BigInt.zero;
      for (final entry in amounts.entries) {
        final amt = parseMoney(entry.value);
        if (amt < BigInt.zero) {
          throw SplitValidationError('Số tiền không được âm');
        }
        result[entry.key] = amt;
        sum += amt;
      }
      if (sum != total) {
        throw SplitValidationError('Tổng các phần chia không bằng tổng tiền');
      }

    case PercentageSplit(:final percents):
      double totalPercent = 0.0;
      for (final pct in percents.values) {
        if (pct < 0) throw SplitValidationError('Phần trăm không được âm');
        totalPercent += pct;
      }

      if ((totalPercent - 100.0).abs() > 0.0001) {
        throw SplitValidationError('Tổng phần trăm phải bằng 100%');
      }

      var allocated = BigInt.zero;
      for (final entry in percents.entries) {
        final pct = entry.value;
        final share = (total * BigInt.from((pct * 10000).round())) ~/ BigInt.from(1000000);
        result[entry.key] = share;
        allocated += share;
      }

      final remainder = total - allocated;
      _applyRemainder(result, payerId, remainder);

    case SharesSplit(:final shares):
      int totalShares = 0;
      for (final s in shares.values) {
        if (s <= 0) throw SplitValidationError('Số suất phải nguyên dương');
        totalShares += s;
      }

      final totalSharesBig = BigInt.from(totalShares);
      var allocated = BigInt.zero;

      for (final entry in shares.entries) {
        final share = (total * BigInt.from(entry.value)) ~/ totalSharesBig;
        result[entry.key] = share;
        allocated += share;
      }

      final remainder = total - allocated;
      _applyRemainder(result, payerId, remainder);
  }

  return result.map((k, v) => MapEntry(k, formatMoney(v)));
}

class BalanceInputs {
  final Map<String, String> paid;
  final Map<String, String> owed;
  final Map<String, String> received;
  final Map<String, String> sent;

  BalanceInputs({
    required this.paid,
    required this.owed,
    required this.received,
    required this.sent,
  });
}

/// Compute balances cho nhóm
Map<String, String> computeBalances(BalanceInputs inputs) {
  final members = <String>{
    ...inputs.paid.keys,
    ...inputs.owed.keys,
    ...inputs.received.keys,
    ...inputs.sent.keys,
  };

  final Map<String, String> balances = {};

  for (final m in members) {
    final paid = parseMoney(inputs.paid[m] ?? '0');
    final owed = parseMoney(inputs.owed[m] ?? '0');
    final received = parseMoney(inputs.received[m] ?? '0');
    final sent = parseMoney(inputs.sent[m] ?? '0');

    final bal = (paid + sent) - (owed + received);
    balances[m] = formatMoney(bal);
  }

  return balances;
}

class SettlementSuggestion {
  final String fromMemberId;
  final String toMemberId;
  final String amount;

  SettlementSuggestion({
    required this.fromMemberId,
    required this.toMemberId,
    required this.amount,
  });

  Map<String, dynamic> toJson() => {
        'fromMemberId': fromMemberId,
        'toMemberId': toMemberId,
        'amount': amount,
      };
}

class _Party {
  final String id;
  BigInt amount;
  _Party(this.id, this.amount);
}

/// Thuật toán tham lam đề xuất thanh toán netting
List<SettlementSuggestion> suggestSettlements(Map<String, String> balances) {
  final List<_Party> debtors = [];
  final List<_Party> creditors = [];

  for (final entry in balances.entries) {
    final bal = parseMoney(entry.value, allowNegative: true);
    if (bal < BigInt.zero) {
      debtors.add(_Party(entry.key, -bal));
    } else if (bal > BigInt.zero) {
      creditors.add(_Party(entry.key, bal));
    }
  }

  debtors.sort((a, b) => b.amount.compareTo(a.amount));
  creditors.sort((a, b) => b.amount.compareTo(a.amount));

  final List<SettlementSuggestion> suggestions = [];
  int i = 0;
  int j = 0;

  while (i < debtors.length && j < creditors.length) {
    final debtor = debtors[i];
    final creditor = creditors[j];

    final settleAmount = debtor.amount < creditor.amount ? debtor.amount : creditor.amount;

    if (settleAmount > BigInt.zero) {
      suggestions.add(SettlementSuggestion(
        fromMemberId: debtor.id,
        toMemberId: creditor.id,
        amount: formatMoney(settleAmount),
      ));
    }

    debtor.amount -= settleAmount;
    creditor.amount -= settleAmount;

    if (debtor.amount == BigInt.zero) i++;
    if (creditor.amount == BigInt.zero) j++;
  }

  return suggestions;
}