import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfx/pdfx.dart';

import '../core/icons.dart';
import '../data/models.dart';
import '../session.dart';
import 'common.dart';

class AttachmentView extends ConsumerStatefulWidget {
  const AttachmentView({
    super.key,
    required this.entryId,
    required this.fileId,
  });
  final String entryId;
  final String fileId;
  @override
  ConsumerState<AttachmentView> createState() => _AttachmentViewState();
}

class _AttachmentViewState extends ConsumerState<AttachmentView> {
  Attachment? _meta;
  Uint8List? _bytes;
  List<Uint8List>? _pages;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final meta = ref
          .read(entriesProvider)
          .firstWhere((e) => e.id == widget.entryId)
          .attachments
          .firstWhere((a) => a.id == widget.fileId);
      final bytes = await ref.read(sessionProvider).repo!.read(meta);
      final pages = meta.isPdf ? await _render(bytes) : [bytes];
      if (!mounted) return;
      setState(() {
        _meta = meta;
        _bytes = bytes;
        _pages = pages;
      });
    } on Object {
      if (mounted) setState(() => _failed = true);
    }
  }

  /// Converte as páginas em imagens, em memória e sem ficheiro temporário.
  static Future<List<Uint8List>> _render(Uint8List bytes) async {
    final doc = await PdfDocument.openData(bytes);
    final out = <Uint8List>[];
    try {
      for (var i = 1; i <= doc.pagesCount && i <= 30; i++) {
        final page = await doc.getPage(i);
        final scale = 1600 / page.width;
        final image = await page.render(
          width: 1600,
          height: page.height * scale,
          format: PdfPageImageFormat.jpeg,
          backgroundColor: '#FFFFFF',
        );
        await page.close();
        if (image != null) out.add(image.bytes);
      }
    } finally {
      await doc.close();
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final pages = _pages;
    final meta = _meta;
    return Scaffold(
      appBar: AppBar(
        title: Text(meta?.kind.label ?? 'Documento'),
        actions: [
          if (meta != null)
            Builder(
              builder: (c) => IconButton(
                tooltip: 'Partilhar',
                icon: const Icon(Ph.share),
                onPressed: () => shareFile(
                  ref,
                  shareOrigin(c),
                  _bytes!,
                  '${meta.kind.name}.${meta.isPdf
                      ? 'pdf'
                      : meta.mime == 'image/png'
                      ? 'png'
                      : 'jpg'}',
                  meta.mime,
                ),
              ),
            ),
        ],
      ),
      body: _failed
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'Não foi possível abrir este documento. O ficheiro pode estar danificado.',
                  textAlign: TextAlign.center,
                ),
              ),
            )
          : pages == null
          ? const Center(child: CircularProgressIndicator())
          : InteractiveViewer(
              maxScale: 6,
              child: pages.length == 1
                  ? Center(child: Image.memory(pages.single))
                  : ListView.separated(
                      itemCount: pages.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (_, i) => Image.memory(pages[i]),
                    ),
            ),
    );
  }
}
