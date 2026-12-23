import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:file_picker/file_picker.dart';
import 'package:finbiz/core/providers/api_providers.dart';
import 'package:finbiz/core/theme/app_theme.dart';
import 'package:finbiz/data/models/finance_models.dart';
import 'package:finbiz/data/repositories/finance_repository.dart';
import 'package:finbiz/data/services/excel_import_service.dart';
import 'package:finbiz/data/services/smart_import_orchestrator.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

class ExcelImportScreen extends ConsumerStatefulWidget {
  const ExcelImportScreen({super.key});

  @override
  ConsumerState<ExcelImportScreen> createState() => _ExcelImportScreenState();
}

class _ExcelImportScreenState extends ConsumerState<ExcelImportScreen> {
  final _service = ExcelImportService();
  ExcelImportWorkbook? _workbook;
  String? _fileName;
  String? _fileHash;
  bool _skipRepeatedFile = true;
  bool _busy = false;
  SmartImportPreview? _preview;
  SmartImportPreparation? _preparation;
  bool _reviewConfirmed = false;

  @override
  Widget build(BuildContext context) {
    final finance = ref.watch(financeRepositoryProvider).value;
    final workbook = _workbook;

    return Scaffold(
      appBar: AppBar(title: const Text('Impor data Excel')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Impor workbook FinBiz',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Gunakan template resmi. FinBiz memeriksa header, format, '
                    'angka, tanggal, kategori, produk, resep, dan relasi '
                    'antar-sheet sebelum data disimpan.',
                  ),
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      OutlinedButton.icon(
                        onPressed: _busy ? null : _downloadTemplate,
                        icon: const Icon(Icons.download_outlined),
                        label: const Text('Unduh template'),
                      ),
                      FilledButton.icon(
                        onPressed: _busy ? null : _chooseWorkbook,
                        icon: const Icon(Icons.upload_file_outlined),
                        label: const Text('Pilih file .xlsx'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          if (workbook != null) ...[
            const SizedBox(height: 12),
            _previewCard(workbook),
          ],
          const SizedBox(height: 12),
          Card(
            child: SwitchListTile(
              value: _skipRepeatedFile,
              onChanged: _busy
                  ? null
                  : (value) => setState(() => _skipRepeatedFile = value),
              title: const Text('Lewati file yang pernah diimpor'),
              subtitle: const Text(
                'File dengan isi identik tidak akan diproses kembali. '
                'Baris duplikat tetap dilewati.',
              ),
              secondary: const Icon(Icons.content_copy_outlined),
            ),
          ),
          if (workbook != null) ...[
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed:
                  !_busy &&
                      workbook.canImport &&
                      (_preview?.canImport ?? false) &&
                      (((_preview?.needReview ?? 0) +
                                  (_preview?.autoMatched ?? 0)) ==
                              0 ||
                          _reviewConfirmed)
                  ? _importWorkbook
                  : null,
              icon: _busy
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.playlist_add_check_rounded),
              label: Text(_busy ? 'Mengimpor...' : 'Impor data valid'),
            ),
          ],
          const SizedBox(height: 20),
          Text('Riwayat impor', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          if (finance == null || finance.importHistory.isEmpty)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(16),
                child: Text('Belum ada riwayat impor.'),
              ),
            )
          else
            ...finance.importHistory.map(_historyTile),
        ],
      ),
    );
  }

  Widget _previewCard(ExcelImportWorkbook workbook) {
    final rows = workbook.rows.values.expand((sheet) => sheet).toList();
    final preview = _preview;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _fileName ?? 'Workbook',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 12),
            if (preview != null) ...[
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _countChip(
                    'Total data',
                    preview.totalData,
                    AppTheme.primaryBlue,
                  ),
                  _countChip('Auto fixed', preview.autoFixed, AppTheme.success),
                  _countChip(
                    'Auto matched',
                    preview.autoMatched,
                    AppTheme.primaryBlue,
                  ),
                  _countChip(
                    'Need review',
                    preview.needReview,
                    AppTheme.warning,
                  ),
                  _countChip(
                    'Fatal errors',
                    preview.fatalErrors,
                    AppTheme.error,
                  ),
                ],
              ),
              const SizedBox(height: 8),
              for (final sheet in preview.sheets)
                if (sheet.total > 0)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text(
                      '${sheet.sheet}: ${sheet.total} baris · '
                      '${sheet.autoFixed} fixed · '
                      '${sheet.autoMatched} matched · '
                      '${sheet.needReview} review · '
                      '${sheet.fatalErrors} fatal',
                      style: const TextStyle(color: AppTheme.textSecondary),
                    ),
                  ),
              if (preview.needReview > 0 || preview.autoMatched > 0)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    value: _reviewConfirmed,
                    onChanged: _busy
                        ? null
                        : (value) =>
                              setState(() => _reviewConfirmed = value ?? false),
                    title: const Text(
                      'Saya telah meninjau saran dan hasil cocok',
                    ),
                    subtitle: const Text(
                      'Konfirmasi diperlukan sebelum rekomendasi, kategori, '
                      'produk, dan konflik dipakai saat impor.',
                    ),
                  ),
                ),
            ],
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _countChip('Baris', workbook.totalRows, AppTheme.primaryBlue),
                _countChip('Valid', workbook.validRows, AppTheme.success),
                _countChip(
                  'Peringatan',
                  workbook.warningRows,
                  AppTheme.warning,
                ),
                _countChip('Tidak valid', workbook.invalidRows, AppTheme.error),
              ],
            ),
            if (workbook.fileErrors.isNotEmpty) ...[
              const SizedBox(height: 12),
              for (final error in workbook.fileErrors)
                _messageLine(error, AppTheme.error),
            ],
            for (final entry in workbook.rows.entries.where(
              (entry) => entry.value.isNotEmpty,
            ))
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: Text('${entry.key} · ${entry.value.length} baris'),
                children: [
                  for (final row in entry.value.take(5))
                    ListTile(
                      dense: true,
                      title: Text('Baris ${row.rowNumber}'),
                      subtitle: Text(
                        row.values.entries
                            .map(
                              (cell) =>
                                  '${cell.key}: ${_service.textValue(row, cell.key)}',
                            )
                            .join(' · '),
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: row.isValid
                          ? const Icon(
                              Icons.check_circle_outline_rounded,
                              color: AppTheme.success,
                            )
                          : const Icon(
                              Icons.error_outline_rounded,
                              color: AppTheme.error,
                            ),
                    ),
                  if (entry.value.length > 5)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(
                        '${entry.value.length - 5} baris lainnya tidak ditampilkan.',
                      ),
                    ),
                ],
              ),
            for (final row in rows.where(
              (row) => row.errors.isNotEmpty || row.warnings.isNotEmpty,
            ))
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${row.sheet} · baris ${row.rowNumber}',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    for (final error in row.errors)
                      _messageLine(error, AppTheme.error),
                    for (final warning in row.warnings)
                      _messageLine(warning, AppTheme.warning),
                  ],
                ),
              ),
            if (rows.isEmpty && workbook.fileErrors.isEmpty)
              const Padding(
                padding: EdgeInsets.only(top: 12),
                child: Text('Tidak ada baris data untuk ditampilkan.'),
              ),
            if (workbook.canImport)
              const Padding(
                padding: EdgeInsets.only(top: 12),
                child: Text(
                  'Validasi berhasil. Baris yang berulang akan dilewati saat impor.',
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _countChip(String label, int count, Color color) => Chip(
    label: Text('$label: $count'),
    side: BorderSide(color: color.withValues(alpha: 0.3)),
    backgroundColor: color.withValues(alpha: 0.08),
  );

  Widget _messageLine(String message, Color color) => Padding(
    padding: const EdgeInsets.only(top: 4),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(Icons.info_outline_rounded, size: 16, color: color),
        const SizedBox(width: 6),
        Expanded(
          child: Text(message, style: TextStyle(color: color)),
        ),
      ],
    ),
  );

  Widget _historyTile(FinanceImportHistory history) {
    final date = history.importedAt.toLocal();
    final formattedDate =
        '${date.day.toString().padLeft(2, '0')}/'
        '${date.month.toString().padLeft(2, '0')}/${date.year} '
        '${date.hour.toString().padLeft(2, '0')}:'
        '${date.minute.toString().padLeft(2, '0')}';
    return Card(
      child: ListTile(
        leading: Icon(
          history.status == 'success'
              ? Icons.check_circle_outline_rounded
              : Icons.info_outline_rounded,
          color: history.status == 'success'
              ? AppTheme.success
              : AppTheme.warning,
        ),
        title: Text(
          history.fileName,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: Text(
          '$formattedDate · ${history.importedCount} diimpor · '
          '${history.skippedCount} dilewati · ${history.failedCount} gagal',
        ),
      ),
    );
  }

  Future<void> _downloadTemplate() async {
    try {
      final bytes = _service.createTemplateBytes();
      await FilePicker.platform.saveFile(
        dialogTitle: 'Simpan template impor FinBiz',
        fileName: 'template_impor_finbiz.xlsx',
        bytes: bytes,
        type: FileType.custom,
        allowedExtensions: const ['xlsx'],
      );
    } catch (error) {
      _showMessage('Template gagal disimpan: $error');
    }
  }

  Future<void> _chooseWorkbook() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['xlsx'],
        withData: true,
      );
      if (result == null) return;
      final file = result.files.single;
      setState(() {
        _busy = true;
        _workbook = null;
        _fileName = null;
        _fileHash = null;
        _preparation = null;
        _preview = null;
        _reviewConfirmed = false;
      });
      final bytes = file.bytes;
      if (bytes == null || bytes.isEmpty) {
        throw StateError('File tidak dapat dibaca dari perangkat.');
      }

      final profile = await ref.read(currentProfileProvider.future);
      if (profile == null) throw StateError('Profil usaha belum tersedia.');
      final parsed = _service.parse(Uint8List.fromList(bytes));
      final fileHash = sha256.convert(bytes).toString();
      final preparation = ref
          .read(financeRepositoryProvider.notifier)
          .prepareWorkbook(
            parsedWorkbook: parsed,
            fileName: file.name,
            fileHash: fileHash,
            currentProfile: profile.businessProfile,
          );
      if (!mounted) return;
      setState(() {
        _workbook = preparation.workbook;
        _fileName = file.name;
        _fileHash = fileHash;
        _preparation = preparation;
        _preview = preparation.preview;
        _reviewConfirmed = false;
        _busy = false;
      });
    } catch (error) {
      if (mounted) setState(() => _busy = false);
      _showMessage('File Excel tidak dapat diproses: $error');
    }
  }

  Future<void> _importWorkbook() async {
    final workbook = _workbook;
    final fileName = _fileName;
    final fileHash = _fileHash;
    final preparation = _preparation;
    if (workbook == null ||
        fileName == null ||
        fileHash == null ||
        preparation == null) {
      return;
    }
    const orchestrator = SmartImportOrchestrator();
    final confirmation = SmartImportConfirmation(
      acceptedAutoMatches:
          (preparation.preview.autoMatched == 0) || _reviewConfirmed,
      acceptedReview: (preparation.preview.needReview == 0) || _reviewConfirmed,
    );
    if (!orchestrator.canProceed(
      preparation: preparation,
      confirmation: confirmation,
    )) {
      _showMessage('Konfirmasi saran atau perbaiki fatal error sebelum impor.');
      return;
    }
    setState(() => _busy = true);
    try {
      final profile = await ref.read(currentProfileProvider.future);
      if (profile == null) throw StateError('Profil usaha belum tersedia.');
      final result = await ref
          .read(financeRepositoryProvider.notifier)
          .importWorkbook(
            workbook: workbook,
            fileName: fileName,
            fileHash: fileHash,
            currentProfile: profile.businessProfile,
            skipRepeatedFile: _skipRepeatedFile,
          );
      if (!mounted) return;
      setState(() {
        _workbook = null;
        _fileName = null;
        _fileHash = null;
        _preview = null;
        _preparation = null;
        _reviewConfirmed = false;
      });
      _showMessage(
        'Impor selesai: ${result.imported} ditambahkan, '
        '${result.skipped} dilewati.',
      );
    } catch (error) {
      _showMessage('Impor gagal dan data tidak berubah: $error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }
}
