import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../db/app_database.dart';
import '../sync/invoice_sync.dart';
import '../sync/sheets_client.dart';
import '../db/settings_db.dart';
import '../models/sales_hdr.dart';
import '../widgets/delete_invoice_dialog.dart';
import 'invoice_form.dart';
import 'settings_screen.dart';

const _ink = Color(0xFF192538);
const _muted = Color(0xFF5D6B80);
const _border = Color(0xFFE1E6ED);
const _accent = Color(0xFFC74912);
const _orange = Color(0xFFEC6729);
const _teal = Color(0xFF0B877F);
const _background = Color(0xFFF5F7FA);
const _title = TextStyle(
  color: _ink,
  fontSize: 17,
  fontWeight: FontWeight.w700,
  letterSpacing: -0.35,
);
const _caption = TextStyle(
  color: _muted,
  fontSize: 13,
  fontWeight: FontWeight.w500,
);

class InvoiceListScreen extends StatefulWidget {
  const InvoiceListScreen({super.key});

  @override
  State<InvoiceListScreen> createState() => _InvoiceListScreenState();
}

class _InvoiceMonthGroup {
  final String label;
  final List<SalesHdr> invoices = [];

  _InvoiceMonthGroup({required this.label});
}

class _InvoiceListScreenState extends State<InvoiceListScreen> with WidgetsBindingObserver {
  bool _linked = false;
  String? _syncWarning;

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _linked && !_loading &&
        ModalRoute.of(context)?.isCurrent == true) {
      _load();
    }
  }

  List<SalesHdr> _invoices = [];
  Map<String, String> _settings = {};
  bool _loading = true;

  String get _companyName {
    final name = _settings[SettingsDb.keyCoName]?.trim() ?? '';
    return name.isEmpty ? 'Invo' : name;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() => _loading = true);
    _syncWarning = null;
    try {
      _linked = await InvoiceSync.instance.refresh();
    } catch (error) {
      _linked = true;
      _syncWarning = error is SyncError ? error.message : 'Sync failed. Check Settings.';
    }
    final results = await Future.wait([
      AppDatabase.getAllHdr(),
      AppDatabase.getDefaultStrings(),
    ]);
    final invoices = List<SalesHdr>.from(results[0] as List<SalesHdr>);
    invoices.sort(_compareInvoices);
    if (!mounted) return;
    setState(() {
      _invoices = invoices;
      _settings = results[1] as Map<String, String>;
      _loading = false;
    });
  }

  int _compareInvoices(SalesHdr a, SalesHdr b) {
    final ad = a.invDt;
    final bd = b.invDt;
    if (ad == null && bd == null) {
      return (b.id ?? 0).compareTo(a.id ?? 0);
    }
    if (ad == null) return 1;
    if (bd == null) return -1;
    final cmp = bd.compareTo(ad);
    if (cmp != 0) return cmp;
    return (b.id ?? 0).compareTo(a.id ?? 0);
  }

  Future<void> _delete(SalesHdr hdr) async {
    if (hdr.id != null && await confirmInvoiceDeletion(context, hdr)) {
      if (!mounted) return;
      setState(() => _loading = true);
      try {
        await InvoiceSync.instance.delete(hdr.id!);
        await _load();
      } catch (error) {
        if (!mounted) return;
        setState(() => _loading = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(error is SyncError ? error.message : 'Deletion unconfirmed. Refresh to check.'),
        ));
      }
    }
  }

  List<_InvoiceMonthGroup> _groups() {
    final map = <String, _InvoiceMonthGroup>{};
    for (final inv in _invoices) {
      final dt = inv.invDt;
      final key = dt == null
          ? 'undated'
          : '${dt.year}-${dt.month.toString().padLeft(2, '0')}';
      final existing = map[key];
      if (existing != null) {
        existing.invoices.add(inv);
        continue;
      }
      final label = dt == null
          ? 'Undated invoices'
          : DateFormat('MMMM yyyy').format(dt);
      final group = _InvoiceMonthGroup(label: label);
      group.invoices.add(inv);
      map[key] = group;
    }
    return map.values.toList();
  }

  double get _totalSales => _invoices.fold(0.0, (sum, inv) => sum + inv.taxAt);

  double get _thisMonthSales {
    final now = DateTime.now();
    return _invoices.fold(0.0, (sum, inv) {
      final dt = inv.invDt;
      if (dt == null) return sum;
      final sameMonth = dt.year == now.year && dt.month == now.month;
      return sameMonth ? sum + inv.taxAt : sum;
    });
  }

  int get _thisMonthCount {
    final now = DateTime.now();
    return _invoices.where((inv) {
      final dt = inv.invDt;
      return dt != null && dt.year == now.year && dt.month == now.month;
    }).length;
  }

  double get _averageBill =>
      _invoices.isEmpty ? 0 : _totalSales / _invoices.length;

  String get _latestBillDate {
    for (final inv in _invoices) {
      final dt = inv.invDt;
      if (dt != null) return DateFormat('dd MMM yyyy').format(dt);
    }
    return 'No invoices';
  }

  final _currency = NumberFormat.currency(
    locale: 'en_IN',
    symbol: '₹',
    decimalDigits: 2,
  );
  String _money(double value) => _currency.format(value);
  String _count(int n) => '$n invoice${n == 1 ? '' : 's'}';

  Future<void> _open(Widget screen) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _background,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            final margin = math.max(
              width < 600 ? 14.0 : 28.0,
              (width - 1440) / 2,
            );
            final content = width - margin * 2;
            final compact = content < 680;
            final groups = _groups();
            return Column(
              children: [
                AbsorbPointer(absorbing: _loading, child: _toolbar(margin, compact)),
                if (_linked && !_loading)
                  Container(
                    color: _syncWarning == null ? const Color(0xFFE3F5EF) : const Color(0xFFFFF1DF),
                    padding: EdgeInsets.symmetric(horizontal: margin),
                    child: Row(children: [
                      Icon(_syncWarning == null ? Icons.cloud_done_outlined : Icons.cloud_off_outlined,
                          size: 18, color: _ink),
                      const SizedBox(width: 10),
                      Expanded(child: Text(_syncWarning == null ? 'Google Sheets synced'
                          : 'Showing local invoices. $_syncWarning', style: _caption)),
                      IconButton(tooltip: 'Sync now', onPressed: _load, icon: const Icon(Icons.refresh)),
                    ]),
                  ),
                Expanded(
                  child: _loading
                      ? const Center(
                          child: CircularProgressIndicator(color: _accent),
                        )
                      : RefreshIndicator(
                          onRefresh: _load,
                          color: _accent,
                          child: ListView.builder(
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: EdgeInsets.fromLTRB(
                              margin,
                              compact ? 18 : 28,
                              margin,
                              28,
                            ),
                            itemCount: 1 + math.max(1, groups.length),
                            itemBuilder: (_, index) {
                              if (index == 0) {
                                return _overview(content, compact);
                              }
                              if (groups.isEmpty) return _emptyState();
                              return Padding(
                                padding: const EdgeInsets.only(bottom: 16),
                                child: _month(groups[index - 1], compact),
                              );
                            },
                          ),
                        ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _toolbar(double margin, bool compact) => Container(
    padding: EdgeInsets.symmetric(
      horizontal: margin,
      vertical: compact ? 8 : 12,
    ),
    decoration: const BoxDecoration(
      color: Colors.white,
      border: Border(bottom: BorderSide(color: _border)),
    ),
    child: Row(
      children: [
        Container(
          padding: const EdgeInsets.all(7),
          decoration: BoxDecoration(
            color: _orange,
            borderRadius: BorderRadius.circular(10),
          ),
          child: const Icon(
            Icons.receipt_long_rounded,
            size: 22,
            color: Colors.white,
          ),
        ),
        const SizedBox(width: 9),
        Expanded(
          child: Row(
            children: [
              const Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    'Invo',
                    style: TextStyle(
                      color: _ink,
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -1,
                    ),
                  ),
                ),
              ),
              if (!compact && _companyName != 'Invo') ...[
                Container(
                  width: 1,
                  height: 24,
                  color: _border,
                  margin: const EdgeInsets.symmetric(horizontal: 20),
                ),
                Flexible(
                  flex: 5,
                  child: Text(
                    _companyName,
                    overflow: TextOverflow.ellipsis,
                    style: _title.copyWith(fontSize: 15),
                  ),
                ),
              ],
            ],
          ),
        ),
        IconButton(
          tooltip: 'Settings',
          onPressed: () => _open(const SettingsScreen()),
          icon: const Icon(Icons.settings_outlined, color: _muted, size: 22),
        ),
        SizedBox(width: compact ? 4 : 14),
        FilledButton.icon(
          onPressed: () => _open(const InvoiceForm()),
          icon: const Icon(Icons.add, size: 20),
          label: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: compact ? 100 : 180),
            child: const FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                'New Invoice',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
          ),
          style: FilledButton.styleFrom(
            minimumSize: const Size(0, 44),
            padding: EdgeInsets.symmetric(horizontal: compact ? 12 : 18),
            backgroundColor: _accent,
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
        ),
      ],
    ),
  );

  Widget _overview(double width, bool compact) {
    final year = _chartYear;
    final stats = _monthlyStatsFor(year);
    final gap = compact ? 12.0 : 18.0;
    final cols = width >= 940
        ? 4
        : width >= 280
        ? 2
        : 1;
    final cardWidth = (width - gap * (cols - 1)) / cols;
    final latest = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.schedule_rounded, color: _muted, size: 16),
        const SizedBox(width: 6),
        Flexible(
          child: Text('Latest invoice  ·  $_latestBillDate', style: _caption),
        ),
      ],
    );
    final revenue = stats.map((e) => e.revenue).toList();
    final counts = stats.map((e) => e.count.toDouble()).toList();
    final panels = [
      _chart(
        'Monthly revenue',
        year,
        revenue,
        _money(revenue.reduce((a, b) => a + b)),
        false,
      ),
      _chart(
        'Invoice volume',
        year,
        counts,
        _count(counts.reduce((a, b) => a + b).toInt()),
        true,
      ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (compact && _companyName != 'Invo')
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Text(_companyName, style: _caption),
          ),
        Row(
          children: [
            Expanded(
              child: Text(
                'Invoice dashboard',
                style: _title.copyWith(
                  fontSize: compact ? 24 : 29,
                  letterSpacing: -0.9,
                ),
              ),
            ),
            if (!compact && _invoices.isNotEmpty) latest,
          ],
        ),
        if (compact && _invoices.isNotEmpty) ...[
          const SizedBox(height: 5),
          latest,
        ],
        SizedBox(height: gap),
        Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            _metric(
              cardWidth,
              'Invoices',
              '${_invoices.length}',
              Icons.description_outlined,
              const Color(0xFF4764C6),
            ),
            _metric(
              cardWidth,
              'Total sales',
              _money(_totalSales),
              Icons.account_balance_wallet_outlined,
              _accent,
            ),
            _metric(
              cardWidth,
              'This month ($_thisMonthCount)',
              _money(_thisMonthSales),
              Icons.calendar_today_outlined,
              _teal,
            ),
            _metric(
              cardWidth,
              'Average bill',
              _money(_averageBill),
              Icons.bar_chart_rounded,
              const Color(0xFF8152BB),
            ),
          ],
        ),
        SizedBox(height: gap),
        if (width >= 850)
          Row(
            spacing: gap,
            children: [for (final panel in panels) Expanded(child: panel)],
          )
        else
          Column(spacing: gap, children: panels),
        const SizedBox(height: 24),
        Row(
          children: [
            Expanded(
              child: Text(
                'Invoice history',
                style: _title.copyWith(fontSize: 20),
              ),
            ),
            Text(_count(_invoices.length), style: _caption),
          ],
        ),
        const SizedBox(height: 12),
      ],
    );
  }

  Widget _metric(
    double width,
    String name,
    String value,
    IconData icon,
    Color color,
  ) {
    final small = width < 225;
    return SizedBox(
      width: width,
      child: _panel(
        Padding(
          padding: EdgeInsets.all(small ? 12 : 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: .10),
                      borderRadius: BorderRadius.circular(9),
                    ),
                    padding: EdgeInsets.all(small ? 6 : 8),
                    child: Icon(icon, color: color, size: small ? 16 : 19),
                  ),
                  SizedBox(width: small ? 7 : 11),
                  Expanded(
                    child: _fit(
                      name,
                      _caption.copyWith(fontSize: small ? 13 : 14),
                    ),
                  ),
                ],
              ),
              SizedBox(height: small ? 9 : 12),
              SizedBox(
                height: small ? 29 : 36,
                child: _fit(
                  value,
                  _title.copyWith(
                    fontSize: small ? 21 : 26,
                    letterSpacing: -.65,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _fit(String value, TextStyle style, {bool right = false}) => FittedBox(
    fit: BoxFit.scaleDown,
    alignment: right ? Alignment.centerRight : Alignment.centerLeft,
    child: Text(value, style: style),
  );

  Widget _panel(Widget child) => Container(
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: _border),
      boxShadow: const [
        BoxShadow(
          color: Color(0x050F243D),
          blurRadius: 8,
          offset: Offset(0, 3),
        ),
      ],
    ),
    child: child,
  );

  Widget _chart(
    String title,
    int year,
    List<double> values,
    String summary,
    bool bars,
  ) {
    return _panel(
      Padding(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(child: Text(title, style: _title)),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: _background,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text('$year', style: _caption),
                ),
              ],
            ),
            const SizedBox(height: 3),
            Text(summary, style: _caption),
            const SizedBox(height: 18),
            Semantics(
              label: [
                for (var i = 0; i < values.length; i++)
                  '${_monthLabels[i]} ${bars ? _count(values[i].toInt()) : _money(values[i])}',
              ].join(', '),
              child: CustomPaint(
                painter: _MonthlyPlot(values, bars),
                child: const SizedBox(width: double.infinity, height: 170),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _month(_InvoiceMonthGroup group, bool compact) {
    final rows = group.invoices;
    final sum = rows.fold<double>(0, (total, inv) => total + inv.taxAt);
    return _panel(
      Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            Padding(
              padding: EdgeInsets.symmetric(
                horizontal: compact ? 14 : 20,
                vertical: 15,
              ),
              child: Row(
                children: [
                  if (!compact) ...[
                    const Icon(
                      Icons.calendar_month_outlined,
                      color: _muted,
                      size: 19,
                    ),
                    const SizedBox(width: 9),
                  ],
                  Expanded(
                    flex: 3,
                    child: Flex(
                      direction: compact ? Axis.vertical : Axis.horizontal,
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: compact
                          ? CrossAxisAlignment.start
                          : CrossAxisAlignment.center,
                      children: [
                        Flexible(
                          fit: FlexFit.loose,
                          child: Text(
                            group.label,
                            style: _title.copyWith(fontSize: compact ? 15 : 16),
                          ),
                        ),
                        if (!compact) const SizedBox(width: 12),
                        Text(_count(rows.length), style: _caption),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: _fit(
                      _money(sum),
                      _title.copyWith(fontSize: 16),
                      right: true,
                    ),
                  ),
                ],
              ),
            ),
            if (!compact)
              Container(
                padding: const EdgeInsets.symmetric(vertical: 10),
                color: _background,
                child: _columns([
                  for (final value in [
                    '#',
                    'Invoice no.',
                    'Receiver',
                    'Date',
                    'Total',
                  ])
                    Text(
                      value,
                      style: _caption,
                      textAlign: value == 'Total'
                          ? TextAlign.right
                          : TextAlign.left,
                    ),
                  const SizedBox.shrink(),
                ]),
              ),
            for (var i = 0; i < rows.length; i++) ...[
              const Divider(height: 1, color: _border),
              _invoiceRow(rows[i], i, compact),
            ],
          ],
        ),
      ),
    );
  }

  Widget _columns(List<Widget> cells) => Padding(
    padding: const EdgeInsets.only(left: 20, right: 6),
    child: Row(
      spacing: 12,
      children: [
        SizedBox(width: 30, child: cells[0]),
        Expanded(flex: 2, child: cells[1]),
        Expanded(flex: 4, child: cells[2]),
        Expanded(flex: 2, child: cells[3]),
        Expanded(flex: 2, child: cells[4]),
        SizedBox(width: 48, child: cells[5]),
      ],
    ),
  );

  Widget _invoiceRow(SalesHdr inv, int i, bool compact) {
    final date = inv.invDt == null
        ? '—'
        : DateFormat('dd MMM yyyy').format(inv.invDt!);
    final number = inv.invNo.isEmpty ? '—' : inv.invNo;
    final name = inv.rName.isEmpty ? '—' : inv.rName;
    final strong = _title.copyWith(fontSize: 14, letterSpacing: 0);
    final total = _fit(_money(inv.taxAt), strong, right: true);
    final remove = IconButton(
      tooltip: 'Delete invoice',
      icon: const Icon(Icons.delete_outline_rounded, size: 20),
      color: const Color(0xFFAF4242),
      onPressed: () => _delete(inv),
    );
    return InkWell(
      onTap: () => _open(InvoiceForm(hdrId: inv.id)),
      child: compact
          ? Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 2, 12),
              child: Row(
                children: [
                  Expanded(
                    flex: 5,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          name,
                          style: strong,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '#$number  ·  $date',
                          style: _caption.copyWith(fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(flex: 4, child: total),
                  remove,
                ],
              ),
            )
          : Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: _columns([
                Text('${i + 1}', style: _caption),
                Text(number, style: strong),
                Row(
                  children: [
                    CircleAvatar(
                      radius: 16,
                      backgroundColor: const Color(0xFFEBEFF8),
                      child: Text(
                        name.characters.first.toUpperCase(),
                        style: strong.copyWith(color: const Color(0xFF48608B)),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        name,
                        style: _caption.copyWith(color: _ink, fontSize: 14),
                      ),
                    ),
                  ],
                ),
                Text(date, style: _caption),
                total,
                remove,
              ]),
            ),
    );
  }

  Widget _emptyState() => _panel(
    const Padding(
      padding: EdgeInsets.all(28),
      child: Column(
        children: [
          Icon(Icons.receipt_long_outlined, size: 36, color: _muted),
          SizedBox(height: 10),
          Text('No invoices yet', style: _title),
          SizedBox(height: 4),
          Text(
            'Select New Invoice to create your first bill.',
            textAlign: TextAlign.center,
            style: _caption,
          ),
        ],
      ),
    ),
  );

  int get _chartYear {
    for (final inv in _invoices) {
      final dt = inv.invDt;
      if (dt != null) return dt.year;
    }
    return DateTime.now().year;
  }

  List<_MonthlyStat> _monthlyStatsFor(int year) {
    return List.generate(12, (monthIndex) {
      final month = monthIndex + 1;
      final monthInvoices = _invoices
          .where((inv) {
            final dt = inv.invDt;
            return dt != null && dt.year == year && dt.month == month;
          })
          .toList(growable: false);
      final revenue = monthInvoices.fold<double>(
        0,
        (sum, inv) => sum + inv.taxAt,
      );
      return _MonthlyStat(revenue: revenue, count: monthInvoices.length);
    });
  }
}

const _monthLabels = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

class _MonthlyStat {
  final double revenue;
  final int count;
  const _MonthlyStat({required this.revenue, required this.count});
}

class _MonthlyPlot extends CustomPainter {
  final List<double> values;
  final bool bars;
  _MonthlyPlot(this.values, this.bars);

  @override
  void paint(Canvas canvas, Size size) {
    final peak = values.reduce(math.max);
    final step = math.max(1.0, (peak / 4).ceilToDouble());
    final unit = math.pow(10, (math.log(step) / math.ln10).floor()).toDouble();
    final interval = (step / unit).ceil() * unit;
    final bottom = size.height - 24;
    const top = 8.0;
    final left = bars ? 30.0 : 48.0;
    final slot = (size.width - left) / 12;
    final grid = Paint()..color = _border;
    final compact = NumberFormat.compact(locale: 'en_IN');
    void tick(String value, double x, double y, {bool center = false}) {
      final text = TextPainter(
        text: TextSpan(
          text: value,
          style: TextStyle(
            fontSize: center && slot < 26 ? 10 : 11,
            color: _muted,
          ),
        ),
        textDirection: ui.TextDirection.ltr,
      )..layout();
      text.paint(
        canvas,
        Offset(x - text.width * (center ? .5 : 1), y - text.height / 2),
      );
    }

    for (var i = 0; i <= 4; i++) {
      final y = bottom - (bottom - top) * i / 4;
      tick('${bars ? '' : '₹'}${compact.format(i * interval)}', left - 8, y);
      for (var x = left; x < size.width; x += 7) {
        canvas.drawLine(
          Offset(x, y),
          Offset(math.min(x + 4, size.width), y),
          grid,
        );
      }
    }

    final points = <Offset>[];
    for (var i = 0; i < 12; i++) {
      final x = left + (i + .5) * slot;
      final y = bottom - values[i] / (4 * interval) * (bottom - top);
      points.add(Offset(x, y));
      tick(
        slot < 22 ? _monthLabels[i][0] : _monthLabels[i],
        x,
        size.height - 7,
        center: true,
      );
      if (bars && values[i] > 0) {
        final w = math.min(32.0, slot * .56);
        canvas.drawRRect(
          RRect.fromRectAndCorners(
            Rect.fromLTRB(x - w / 2, y, x + w / 2, bottom),
            topLeft: const Radius.circular(5),
            topRight: const Radius.circular(5),
          ),
          Paint()..color = _teal,
        );
      }
    }
    if (bars) return;
    final line = Path()..moveTo(points.first.dx, points.first.dy);
    for (var i = 1; i < points.length; i++) {
      final a = points[i - 1], b = points[i];
      line.cubicTo(a.dx + slot * .4, a.dy, b.dx - slot * .4, b.dy, b.dx, b.dy);
    }
    final fill = Path.from(line)
      ..lineTo(points.last.dx, bottom)
      ..lineTo(points.first.dx, bottom)
      ..close();
    canvas.drawPath(
      fill,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0x4DEC6729), Color(0x06EC6729)],
        ).createShader(Offset.zero & size),
    );
    canvas.drawPath(
      line,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..color = _orange,
    );
    for (final point in points) {
      canvas.drawCircle(point, 3.5, Paint()..color = _orange);
      canvas.drawCircle(point, 1.6, Paint()..color = Colors.white);
    }
  }

  @override
  bool shouldRepaint(_MonthlyPlot oldDelegate) =>
      values != oldDelegate.values || bars != oldDelegate.bars;
}
