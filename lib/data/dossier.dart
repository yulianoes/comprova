import 'dart:convert';
import 'dart:isolate';

import 'package:archive/archive.dart';
import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../core/about.dart';
import '../core/format.dart';
import '../domain/irps.dart';
import 'models.dart';
import 'profile.dart';
import 'repository.dart';

/// Dossiê de um ano para entregar a um contabilista: resumo em PDF, lista em
/// CSV e os documentos originais. Sai da app SEM cifra.
abstract final class Dossier {
  static Future<Uint8List> build(Repository repo, int year) async {
    final entries = repo.entries().where((e) => e.date.year == year).toList()
      ..sort((a, b) => a.date.compareTo(b.date));
    final archive = Archive()
      ..add(
        ArchiveFile.bytes(
          'resumo-$year.pdf',
          await _pdf(entries, year, repo.db.profile()),
        ),
      )
      ..add(
        ArchiveFile.bytes('movimentos-$year.csv', utf8.encode(csv(entries))),
      );
    for (final (i, e) in entries.indexed) {
      for (final (j, a) in e.attachments.indexed) {
        archive.add(ArchiveFile.bytes(_path(i, e, j, a), await repo.read(a)));
      }
    }
    return Isolate.run(() => ZipEncoder().encodeBytes(archive));
  }

  static String _path(int i, Entry e, int j, Attachment a) {
    final ext = switch (a.mime) {
      'application/pdf' => 'pdf',
      'image/png' => 'png',
      _ => 'jpg',
    };
    return 'documentos/${_ref(i)}_${dateKey(e.date)}_${e.nature.name}/'
        '${j + 1}_${a.kind.name}.$ext';
  }

  static String _ref(int i) => (i + 1).toString().padLeft(3, '0');

  static String csv(List<Entry> entries) {
    String cell(Object? v) {
      var s = '${v ?? ''}';
      // Impede que um texto seja executado como fórmula no Excel.
      if (RegExp(r'^[=+\-@\t\r]').hasMatch(s)) s = "'$s";
      return '"${s.replaceAll('"', '""')}"';
    }

    final rows = [
      [
        'N.º', 'Data', 'Sentido', 'Natureza', 'Categoria IRPS', 'Valor (Kz)',
        'Valor bruto (Kz)', 'Imposto retido (Kz)', 'Motivo', 'Entidade', 'NIF',
        'Banco', 'Referência', 'Provas em falta', //
      ],
      for (final (i, e) in entries.indexed)
        [
          _ref(i),
          dateKey(e.date),
          e.isIncome ? 'Entrada' : 'Saída',
          e.nature.label,
          e.nature.category?.letter,
          Fmt.number(e.amount),
          if (e.gross case final g?) Fmt.number(g) else '',
          if (e.withheld case final w?) Fmt.number(w) else '',
          e.reason,
          e.counterparty,
          e.nif,
          e.bank,
          e.reference,
          missingProof(e).join(', '),
        ],
    ];
    return '\uFEFF${rows.map((r) => r.map(cell).join(';')).join('\r\n')}';
  }

  static Future<Uint8List> _pdf(
    List<Entry> entries,
    int year,
    Profile me,
  ) async {
    Future<pw.Font> font(String n) async =>
        pw.Font.ttf(await rootBundle.load('assets/fonts/$n.ttf'));
    final theme = pw.ThemeData.withFont(
      base: await font('Archivo_400Regular'),
      bold: await font('Archivo_700Bold'),
    );
    final s = YearSummary.from(year, entries);
    final grey = PdfColor.fromInt(0xFF5E6178);
    final line = pw.BorderSide(color: PdfColor.fromInt(0xFFDADCE8), width: .6);

    pw.Widget heading(String t) => pw.Padding(
      padding: const pw.EdgeInsets.only(top: 20, bottom: 8),
      child: pw.Text(
        t,
        style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold),
      ),
    );
    pw.Widget table(
      List<String> head,
      List<List<String>> rows,
      Map<int, pw.TableColumnWidth> widths,
      Set<int> right,
    ) => pw.TableHelper.fromTextArray(
      headers: head,
      data: rows,
      columnWidths: widths,
      border: pw.TableBorder(horizontalInside: line, bottom: line, top: line),
      headerStyle: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold),
      headerAlignment: pw.Alignment.centerLeft,
      cellStyle: const pw.TextStyle(fontSize: 8),
      cellPadding: const pw.EdgeInsets.symmetric(vertical: 4, horizontal: 3),
      cellAlignments: {
        for (var i = 0; i < head.length; i++)
          i: right.contains(i) ? pw.Alignment.topRight : pw.Alignment.topLeft,
      },
    );

    final doc = pw.Document(title: 'Movimentos $year', theme: theme)
      ..addPage(
        pw.MultiPage(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.all(40),
          maxPages: 500,
          footer: (c) => pw.Text(
            'Página ${c.pageNumber} de ${c.pagesCount}. Feito com $appName, de $appAuthor.',
            style: pw.TextStyle(fontSize: 8, color: grey),
          ),
          build: (_) => [
            pw.Text(
              'Movimentos e comprovativos de $year',
              style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold),
            ),
            pw.SizedBox(height: 6),
            if (me.name.isNotEmpty)
              pw.Text(
                me.nif.isEmpty ? me.name : '${me.name}, NIF ${me.nif}',
                style: const pw.TextStyle(fontSize: 11),
              ),
            pw.SizedBox(height: 4),
            pw.Text(
              'Registo pessoal feito na app Comprova a '
              '${Fmt.date(DateTime.now())}. Não é um documento fiscal nem '
              'substitui a declaração de IRPS.',
              style: pw.TextStyle(fontSize: 9, color: grey),
            ),
            heading('Rendimentos por categoria'),
            table(
              ['Categoria', 'Recebido (Kz)', 'Bruto (Kz)', 'Retido (Kz)'],
              [
                for (final c in IrpsCategory.values)
                  if (s.categories[c] case final t?)
                    [
                      '${c.letter}: ${c.label}',
                      Fmt.number(t.received),
                      Fmt.number(t.gross),
                      Fmt.number(t.withheld),
                    ],
              ],
              {0: const pw.FlexColumnWidth(2)},
              {1, 2, 3},
            ),
            heading('Despesas de educação, saúde e renda de casa'),
            table(
              ['Despesa', 'Com factura electrónica (Kz)', 'Sem factura (Kz)'],
              [
                for (final n in Nature.values.where((n) => n.deductible))
                  [
                    n.label,
                    Fmt.number(s.deductibleOk[n] ?? 0),
                    Fmt.number(s.deductibleMissing[n] ?? 0),
                  ],
              ],
              {0: const pw.FlexColumnWidth(2)},
              {1, 2},
            ),
            heading('Todos os movimentos'),
            table(
              [
                'N.º', 'Data', 'Natureza', 'Motivo e entidade', 'Valor (Kz)',
                'Falta', //
              ],
              [
                for (final (i, e) in entries.indexed)
                  [
                    _ref(i),
                    dateKey(e.date),
                    e.nature.label,
                    [
                      e.reason,
                      if (e.counterparty.isNotEmpty) e.counterparty,
                    ].join('\n'),
                    '${e.isIncome ? '+' : '-'}${Fmt.number(e.amount)}',
                    missingProof(e).join(', '),
                  ],
              ],
              {
                0: const pw.FixedColumnWidth(28),
                1: const pw.FixedColumnWidth(54),
                2: const pw.FixedColumnWidth(84),
                3: const pw.FlexColumnWidth(2),
                4: const pw.FixedColumnWidth(76),
                5: const pw.FlexColumnWidth(1.2),
              },
              {4},
            ),
          ],
        ),
      );
    return doc.save();
  }
}
