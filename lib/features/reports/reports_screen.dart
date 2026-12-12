import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:finbiz/core/providers/api_providers.dart';
import 'package:finbiz/core/theme/app_colors.dart';
import 'package:finbiz/data/models/finance_models.dart';
import 'package:finbiz/data/repositories/finance_repository.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

enum _ReportPeriod { day, week, month, year, custom }

extension on _ReportPeriod {
  String get label => switch (this) {
    _ReportPeriod.day => 'Harian',
    _ReportPeriod.week => 'Mingguan',
    _ReportPeriod.month => 'Bulanan',
    _ReportPeriod.year => 'Tahunan',
    _ReportPeriod.custom => 'Rentang tanggal',
  };
}

class ReportsScreen extends ConsumerStatefulWidget {
  const ReportsScreen({super.key});

  @override
  ConsumerState<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends ConsumerState<ReportsScreen> {
  _ReportPeriod _period = _ReportPeriod.month;
  DateTime? _customStart;
  DateTime? _customEnd;

  @override
  Widget build(BuildContext context) {
    final financeAsync = ref.watch(financeRepositoryProvider);
    final businessProfile = ref
        .watch(currentProfileProvider)
        .value
        ?.businessProfile;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Laporan keuangan'),
        actions: [
          PopupMenuButton<String>(
            tooltip: 'Ekspor laporan',
            onSelected: (value) {
              final state = financeAsync.value;
              if (state == null) return;
              final range = _range();
              final transactions = _filterTransactions(
                state.transactions,
                range,
              );
              if (value == 'csv') {
                _exportCsv(context, state, transactions, range);
              } else {
                _exportPdf(context, state, transactions, range);
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'csv', child: Text('Ekspor CSV / Excel')),
              PopupMenuItem(value: 'pdf', child: Text('Ekspor PDF')),
            ],
          ),
        ],
      ),
      body: financeAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stackTrace) => Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Laporan gagal dimuat.'),
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: () =>
                    ref.read(financeRepositoryProvider.notifier).refresh(),
                child: const Text('Coba lagi'),
              ),
            ],
          ),
        ),
        data: (state) {
          final range = _range();
          final transactions = _filterTransactions(state.transactions, range);
          final expenseSummary = _expenseSummary(
            transactions,
            state.categories,
          );
          final totalCashIn = _sum(
            transactions
                .where(
                  (item) =>
                      item.isCashTransaction &&
                      item.type == TransactionType.income,
                )
                .map((item) => item.amount),
          );
          final totalCashOut = _sum(
            transactions
                .where(
                  (item) =>
                      item.isCashTransaction &&
                      item.type == TransactionType.expense,
                )
                .map((item) => item.amount),
          );
          final revenue = state.revenueFor(transactions);
          final hpp = _sum(
            transactions
                .where((item) => item.activityType == 'sale')
                .map((item) => item.hpp),
          );
          final grossProfit = state.grossProfitFor(transactions);
          final operatingExpenses = state.operatingExpensesFor(transactions);
          final netProfit = state.netProfitFor(transactions);

          return RefreshIndicator(
            onRefresh: () =>
                ref.read(financeRepositoryProvider.notifier).refresh(),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Laporan ${businessProfile?.categoryLabel ?? 'usaha'}',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        const SizedBox(height: 4),
                        const Text(
                          'Pembelian persediaan dipisahkan dari biaya operasional; HPP diakui saat penjualan tercatat.',
                          style: TextStyle(
                            color: AppColors.textSecondary,
                            height: 1.4,
                          ),
                        ),
                        const SizedBox(height: 14),
                        DropdownButtonFormField<_ReportPeriod>(
                          initialValue: _period,
                          decoration: const InputDecoration(
                            labelText: 'Periode laporan',
                            prefixIcon: Icon(Icons.date_range_outlined),
                          ),
                          items: _ReportPeriod.values
                              .map(
                                (period) => DropdownMenuItem(
                                  value: period,
                                  child: Text(period.label),
                                ),
                              )
                              .toList(),
                          onChanged: (value) {
                            if (value != null) {
                              setState(() => _period = value);
                            }
                          },
                        ),
                        if (_period == _ReportPeriod.custom) ...[
                          const SizedBox(height: 10),
                          OutlinedButton.icon(
                            onPressed: _chooseDateRange,
                            icon: const Icon(Icons.calendar_month_outlined),
                            label: Text(_formatRange(range)),
                          ),
                        ] else ...[
                          const SizedBox(height: 10),
                          Text(
                            _formatRange(range),
                            style: const TextStyle(
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    _ReportMetric(
                      title: 'Pemasukan',
                      value: _currency(revenue),
                      caption: 'Arus kas masuk: ${_currency(totalCashIn)}',
                      color: AppColors.emerald,
                    ),
                    _ReportMetric(
                      title: 'HPP',
                      value: _currency(hpp),
                      caption: 'Berdasarkan penjualan tercatat',
                      color: AppColors.warning,
                    ),
                    _ReportMetric(
                      title: 'Laba kotor',
                      value: _currency(grossProfit),
                      caption: 'Pemasukan bersih - HPP',
                      color: AppColors.deepNavy,
                    ),
                    _ReportMetric(
                      title: 'Biaya operasional',
                      value: _currency(operatingExpenses),
                      caption: 'Arus kas keluar: ${_currency(totalCashOut)}',
                      color: AppColors.error,
                    ),
                    _ReportMetric(
                      title: 'Laba bersih',
                      value: _currency(netProfit),
                      caption: 'Laba kotor - biaya operasional',
                      color: netProfit >= 0
                          ? AppColors.emerald
                          : AppColors.error,
                    ),
                    _ReportMetric(
                      title: 'Nilai persediaan',
                      value: _currency(state.inventoryValue),
                      caption: 'Rata-rata tertimbang bergerak',
                      color: AppColors.deepNavy,
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Wrap(
                      spacing: 24,
                      runSpacing: 12,
                      children: [
                        _DebtMetric(
                          label: 'Piutang',
                          amount: state.receivableTotal,
                          color: AppColors.warning,
                        ),
                        _DebtMetric(
                          label: 'Hutang',
                          amount: state.payableTotal,
                          color: AppColors.error,
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                _ExpenseChart(summary: expenseSummary),
                const SizedBox(height: 14),
                if (transactions.isEmpty)
                  const Card(
                    child: Padding(
                      padding: EdgeInsets.all(22),
                      child: Text(
                        'Belum ada transaksi pada periode ini. Ringkasan persediaan dan hutang/piutang tetap menampilkan posisi saat ini.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: AppColors.textSecondary),
                      ),
                    ),
                  )
                else
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Aktivitas periode ini',
                            style: TextStyle(fontWeight: FontWeight.w800),
                          ),
                          const SizedBox(height: 8),
                          ...transactions
                              .take(12)
                              .map(
                                (item) => ListTile(
                                  contentPadding: EdgeInsets.zero,
                                  title: Text(item.title),
                                  subtitle: Text(
                                    '${item.transactionNumber ?? _activityLabel(item)} · ${DateFormat('dd MMM yyyy', 'id_ID').format(item.date)}',
                                  ),
                                  trailing: Text(
                                    '${item.type == TransactionType.income ? '+' : '-'}${_currency(item.amount)}',
                                    style: TextStyle(
                                      color: item.type == TransactionType.income
                                          ? AppColors.emerald
                                          : AppColors.error,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  ({DateTime start, DateTime end}) _range() {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    switch (_period) {
      case _ReportPeriod.day:
        return (start: today, end: today.add(const Duration(days: 1)));
      case _ReportPeriod.week:
        final monday = today.subtract(Duration(days: today.weekday - 1));
        return (start: monday, end: monday.add(const Duration(days: 7)));
      case _ReportPeriod.month:
        return (
          start: DateTime(now.year, now.month),
          end: DateTime(now.year, now.month + 1),
        );
      case _ReportPeriod.year:
        return (start: DateTime(now.year), end: DateTime(now.year + 1));
      case _ReportPeriod.custom:
        final start = _customStart ?? DateTime(now.year, now.month);
        final end = _customEnd ?? today;
        return (
          start: DateTime(start.year, start.month, start.day),
          end: DateTime(
            end.year,
            end.month,
            end.day,
          ).add(const Duration(days: 1)),
        );
    }
  }

  List<FinanceTransaction> _filterTransactions(
    List<FinanceTransaction> transactions,
    ({DateTime start, DateTime end}) range,
  ) =>
      transactions
          .where(
            (item) =>
                !item.date.isBefore(range.start) &&
                item.date.isBefore(range.end),
          )
          .toList()
        ..sort((a, b) => b.date.compareTo(a.date));

  Future<void> _chooseDateRange() async {
    final range = _range();
    final today = DateTime.now();
    final lastDate = DateTime(today.year, today.month, today.day);
    final requestedStart = _customStart ?? range.start;
    final requestedEnd =
        _customEnd ?? range.end.subtract(const Duration(days: 1));
    final initialEnd = requestedEnd.isAfter(lastDate) ? lastDate : requestedEnd;
    final initialStart = requestedStart.isAfter(initialEnd)
        ? initialEnd
        : requestedStart;
    final selected = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: lastDate,
      initialDateRange: DateTimeRange(start: initialStart, end: initialEnd),
    );
    if (selected == null) return;
    setState(() {
      _customStart = selected.start;
      _customEnd = selected.end;
    });
  }

  String _formatRange(({DateTime start, DateTime end}) range) {
    final inclusiveEnd = range.end.subtract(const Duration(days: 1));
    final dateFormat = DateFormat('dd MMM yyyy', 'id_ID');
    return '${dateFormat.format(range.start)} – ${dateFormat.format(inclusiveEnd)}';
  }

  List<({String category, double amount})> _expenseSummary(
    List<FinanceTransaction> transactions,
    List<FinanceCategory> categories,
  ) {
    final totals = <String, double>{};
    for (final item in transactions.where(
      (transaction) => transaction.type == TransactionType.expense,
    )) {
      final category = categories
          .where((value) => value.id == item.categoryId)
          .firstOrNull;
      final name = category?.name ?? 'Lainnya';
      totals.update(
        name,
        (value) => value + item.amount,
        ifAbsent: () => item.amount,
      );
    }
    return totals.entries
        .map((entry) => (category: entry.key, amount: entry.value))
        .toList()
      ..sort((a, b) => b.amount.compareTo(a.amount));
  }

  Future<void> _exportPdf(
    BuildContext context,
    FinanceState state,
    List<FinanceTransaction> transactions,
    ({DateTime start, DateTime end}) range,
  ) async {
    final document = pw.Document();
    final summary = _expenseSummary(transactions, state.categories);
    final grossProfit = state.grossProfitFor(transactions);
    final operatingExpenses = state.operatingExpensesFor(transactions);
    document.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        build: (_) => [
          pw.Text(
            'Laporan Keuangan FinBiz',
            style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 8),
          pw.Text('Periode: ${_formatRange(range)}'),
          pw.SizedBox(height: 12),
          _pdfMetric('Pemasukan', state.revenueFor(transactions)),
          _pdfMetric(
            'HPP',
            _sum(
              transactions
                  .where((item) => item.activityType == 'sale')
                  .map((item) => item.hpp),
            ),
          ),
          _pdfMetric('Laba kotor', grossProfit),
          _pdfMetric('Biaya operasional', operatingExpenses),
          _pdfMetric('Laba bersih', grossProfit - operatingExpenses),
          _pdfMetric('Nilai persediaan saat ini', state.inventoryValue),
          _pdfMetric('Piutang', state.receivableTotal),
          _pdfMetric('Hutang', state.payableTotal),
          pw.SizedBox(height: 16),
          pw.Text(
            'Pengeluaran berdasarkan kategori',
            style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 8),
          pw.TableHelper.fromTextArray(
            headers: const ['Kategori', 'Jumlah'],
            data: summary
                .map((item) => [item.category, _currency(item.amount)])
                .toList(),
          ),
        ],
      ),
    );
    await Printing.sharePdf(
      bytes: await document.save(),
      filename: 'laporan_finbiz.pdf',
    );
  }

  Future<void> _exportCsv(
    BuildContext context,
    FinanceState state,
    List<FinanceTransaction> transactions,
    ({DateTime start, DateTime end}) range,
  ) async {
    final buffer = StringBuffer(
      'Periode,${_csv(_formatRange(range))}\n'
      'Pemasukan,${state.revenueFor(transactions).toStringAsFixed(0)}\n'
      'HPP,${_sum(transactions.where((item) => item.activityType == 'sale').map((item) => item.hpp)).toStringAsFixed(0)}\n'
      'Laba Kotor,${state.grossProfitFor(transactions).toStringAsFixed(0)}\n'
      'Biaya Operasional,${state.operatingExpensesFor(transactions).toStringAsFixed(0)}\n'
      'Laba Bersih,${state.netProfitFor(transactions).toStringAsFixed(0)}\n'
      'Nilai Persediaan,${state.inventoryValue.toStringAsFixed(0)}\n\n'
      'Tanggal,Nomor,Jenis,Deskripsi,Kuantitas,Satuan,Harga Satuan,Total,HPP,Metode Pembayaran\n',
    );
    for (final item in transactions) {
      buffer.writeln(
        [
          DateFormat('yyyy-MM-dd').format(item.date),
          _csv(item.transactionNumber ?? ''),
          _csv(_activityLabel(item)),
          _csv(item.title),
          item.quantity?.toString() ?? '',
          _csv(item.unit ?? ''),
          item.unitPrice?.toStringAsFixed(0) ?? '',
          item.amount.toStringAsFixed(0),
          item.hpp.toStringAsFixed(0),
          _csv(item.paymentMethod ?? ''),
        ].join(','),
      );
    }
    await FilePicker.platform.saveFile(
      dialogTitle: 'Simpan laporan untuk Excel',
      fileName: 'laporan_finbiz.csv',
      bytes: Uint8List.fromList(utf8.encode(buffer.toString())),
      type: FileType.custom,
      allowedExtensions: const ['csv'],
    );
  }
}

class _ReportMetric extends StatelessWidget {
  const _ReportMetric({
    required this.title,
    required this.value,
    required this.caption,
    required this.color,
  });

  final String title;
  final String value;
  final String caption;
  final Color color;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 220,
    child: Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: const TextStyle(color: AppColors.textSecondary)),
            const SizedBox(height: 6),
            Text(
              value,
              style: TextStyle(
                color: color,
                fontSize: 18,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              caption,
              style: const TextStyle(
                color: AppColors.textSecondary,
                fontSize: 11,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _DebtMetric extends StatelessWidget {
  const _DebtMetric({
    required this.label,
    required this.amount,
    required this.color,
  });

  final String label;
  final double amount;
  final Color color;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: const TextStyle(color: AppColors.textSecondary)),
      Text(
        _currency(amount),
        style: TextStyle(color: color, fontWeight: FontWeight.w800),
      ),
    ],
  );
}

class _ExpenseChart extends StatelessWidget {
  const _ExpenseChart({required this.summary});

  final List<({String category, double amount})> summary;

  @override
  Widget build(BuildContext context) {
    if (summary.isEmpty) {
      return const Card(
        child: Padding(
          padding: EdgeInsets.all(18),
          child: Text('Belum ada pengeluaran pada periode ini.'),
        ),
      );
    }
    final total = _sum(summary.map((item) => item.amount));
    const colors = [
      AppColors.deepNavy,
      AppColors.emerald,
      AppColors.warning,
      AppColors.skyBlue,
    ];
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Pengeluaran menurut kategori',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 210,
              child: PieChart(
                PieChartData(
                  sectionsSpace: 3,
                  centerSpaceRadius: 38,
                  sections: summary.asMap().entries.map((entry) {
                    final item = entry.value;
                    return PieChartSectionData(
                      value: item.amount,
                      title: entry.key < 3 ? item.category : '',
                      color: colors[entry.key % colors.length],
                      radius: 72,
                      titleStyle: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    );
                  }).toList(),
                ),
              ),
            ),
            ...summary.map(
              (item) => ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(item.category),
                subtitle: Text(
                  '${(item.amount / total * 100).toStringAsFixed(1)}% dari total',
                ),
                trailing: Text(
                  _currency(item.amount),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

pw.Widget _pdfMetric(String label, double value) => pw.Padding(
  padding: const pw.EdgeInsets.symmetric(vertical: 3),
  child: pw.Row(
    mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
    children: [pw.Text(label), pw.Text(_currency(value))],
  ),
);

String _activityLabel(FinanceTransaction item) => switch (item.activityType) {
  'sale' => 'Penjualan',
  'purchase' => 'Pembelian persediaan',
  'service_income' => 'Pendapatan jasa',
  'expense' => 'Biaya operasional',
  'sales_return' => 'Retur penjualan',
  'purchase_return' => 'Retur pembelian',
  _ => item.type == TransactionType.income ? 'Pemasukan' : 'Pengeluaran',
};

double _sum(Iterable<double> values) =>
    values.fold<double>(0, (total, value) => total + value);

String _currency(double value) => NumberFormat.currency(
  symbol: 'Rp ',
  locale: 'id_ID',
  decimalDigits: 0,
).format(value);

String _csv(String value) => '"${value.replaceAll('"', '""')}"';
