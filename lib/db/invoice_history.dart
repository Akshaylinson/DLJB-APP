import 'app_database.dart';

typedef ReceiverDetails = ({
  String address,
  String gst,
  String phone,
  String state,
  String code,
});

typedef InvoiceSuggestion = ({
  String value,
  String key,
  ReceiverDetails? receiver,
});

enum InvoiceHistoryField {
  state('state'),
  stateCode('sta_cd'),
  vehicle('veh_no'),
  place('pl_sup'),
  transport('tra_md'),
  receiver('r_name');

  const InvoiceHistoryField(this.column);
  final String column;

  String normalize(String text) {
    final lower = text.trim().toLowerCase();
    return this == vehicle
        ? lower.replaceAll(RegExp(r'[\s-]+'), '')
        : lower.replaceAll(RegExp(r'\s+'), ' ');
  }

  // Read only the columns needed by this input. The saved invoices remain
  // the single source of history, including edits and deletions.
  Future<List<InvoiceSuggestion>> load() async {
    final db = await AppDatabase.db;
    final rows = await db.query(
      'sales_hdr',
      columns: [
        column,
        if (this == receiver) ...['r_add', 'r_gst', 'r_ph', 'r_stat', 'r_s_cd'],
      ],
      where: "trim($column) <> ''",
      orderBy: 'id DESC',
    );
    final seen = <(String, ReceiverDetails?)>{};
    final results = <InvoiceSuggestion>[];
    for (final row in rows) {
      String read(String field) => (row[field] as String?)?.trim() ?? '';
      final value = read(column);
      final key = normalize(value);
      final details = this == receiver
          ? (
              address: read('r_add'),
              gst: read('r_gst'),
              phone: read('r_ph'),
              state: read('r_stat'),
              code: read('r_s_cd'),
            )
          : null;
      if (key.isNotEmpty && seen.add((key, details))) {
        results.add((value: value, key: key, receiver: details));
      }
    }
    return results;
  }
}
