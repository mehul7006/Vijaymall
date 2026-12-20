import 'package:flutter/material.dart';

import '../data/api/api_exception.dart';
import '../data/api/api_service.dart' show Api;
import '../data/purchase_file_view.dart' show downloadBytes;
import '../state/gu_strings.dart';
import 'buttons.dart';
import 'toast.dart';

/// "Download PDF" and "Download Excel" for a report: both ask the server's
/// `<path>?format=pdf|xlsx&<query>` export, which writes the same report as on
/// the screen, and save the file in the browser's Downloads.
class ReportDownloadButtons extends StatefulWidget {
  /// The export endpoint, such as `/admin/reports/day-book/export`.
  final String path;

  /// The report's own filters (dates, tab, source...), sent with the format.
  final Map<String, String> query;

  /// The file name when the server does not give one, without extension.
  final String fileName;

  const ReportDownloadButtons({super.key, required this.path, this.query = const {}, required this.fileName});

  @override
  State<ReportDownloadButtons> createState() => _ReportDownloadButtonsState();
}

class _ReportDownloadButtonsState extends State<ReportDownloadButtons> {
  String? _busy;

  Future<void> _get(String format) async {
    if (_busy != null) return;
    setState(() => _busy = format);
    try {
      final (bytes, name) = await Api.instance.client.download(widget.path, query: {...widget.query, 'format': format});
      final pdf = format == 'pdf';
      final file = name ?? '${widget.fileName}.${pdf ? 'pdf' : 'xlsx'}';
      final ok = downloadBytes(bytes, file,
          pdf ? 'application/pdf' : 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet');
      showToast(ok ? '${gt('Downloaded')} $file' : gt('Could not download the file here.'), ok ? 'success' : 'error');
    } on ApiException catch (e) {
      showToast(gt(e.message), 'error');
    } catch (_) {
      showToast(gt('Could not download the file'), 'error');
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  @override
  Widget build(BuildContext context) => Wrap(spacing: 10, runSpacing: 10, children: [
        AppButton(gt('Download PDF'), icon: 'download', size: BtnSize.sm, loading: _busy == 'pdf', onTap: () => _get('pdf')),
        AppButton(gt('Download Excel'), icon: 'download', size: BtnSize.sm, variant: BtnVariant.secondary,
            loading: _busy == 'xlsx', onTap: () => _get('xlsx')),
      ]);
}
