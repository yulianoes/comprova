import 'package:material_ui/material_ui.dart';

import '../core/icons.dart';
import '../core/theme.dart';
import '../data/models.dart';

extension NatureLook on Nature {
  IconData get icon => switch (this) {
    Nature.salario => Ph.briefcase,
    Nature.servicos => Ph.wrench,
    Nature.juros => Ph.trendUp,
    Nature.rendaRecebida => Ph.buildings,
    Nature.venda => Ph.tag,
    Nature.apoioFamiliar => Ph.people,
    Nature.emprestimoRecebido || Nature.emprestimoConcedido => Ph.handshake,
    Nature.contaPropria || Nature.contaPropriaSaida => Ph.transfer,
    Nature.reembolso => Ph.undo,
    Nature.porExplicar => Ph.question,
    Nature.educacao => Ph.education,
    Nature.saude => Ph.health,
    Nature.habitacao => Ph.house,
    Nature.outraDespesa => Ph.receipt,
  };

  /// Uma linha a dizer para que serve esta escolha.
  String? get hint => switch (this) {
    Nature(category: final c?) => 'IRPS, categoria ${c.letter}',
    Nature(deductible: true) => 'Pode contar para deduções',
    _ => null,
  };
}

class NatureIcon extends StatelessWidget {
  const NatureIcon(this.nature, {super.key, this.warn = false});
  final Nature nature;
  final bool warn;
  @override
  Widget build(BuildContext context) {
    final ink = Tinta.of(context);
    return SizedBox.square(
      dimension: 44,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              color: ink.sheet,
              borderRadius: BorderRadius.circular(13),
            ),
            child: Center(child: Icon(nature.icon, size: 23, color: ink.text)),
          ),
          if (warn)
            Positioned(
              right: -3,
              bottom: -3,
              child: Container(
                width: 14,
                height: 14,
                decoration: BoxDecoration(
                  color: ink.missing,
                  shape: BoxShape.circle,
                  border: Border.all(color: ink.paper, width: 2.5),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Folha inferior para escolher a natureza do movimento.
Future<Nature?> pickNature(BuildContext context, Nature current) =>
    showModalBottomSheet<Nature>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      constraints: const BoxConstraints(maxWidth: 560),
      builder: (c) => ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        children: [
          Text(
            current.direction == Direction.entrada
                ? 'De onde veio o dinheiro?'
                : 'Para que foi o dinheiro?',
            style: Theme.of(c).textTheme.titleLarge,
          ),
          const SizedBox(height: 8),
          for (final n in Nature.values)
            if (n.direction == current.direction)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: NatureIcon(n),
                title: Text(n.label),
                subtitle: n.hint == null ? null : Text(n.hint!),
                trailing: n == current
                    ? Icon(Ph.check, color: Tinta.of(c).stamp)
                    : null,
                onTap: () => Navigator.pop(c, n),
              ),
        ],
      ),
    );

extension DocLook on DocKind {
  IconData get icon => switch (this) {
    DocKind.comprovativo => Ph.receipt,
    DocKind.reciboVencimento => Ph.fileText,
    DocKind.facturaElectronica => Ph.invoice,
    DocKind.contrato => Ph.signature,
    DocKind.declaracao => Ph.pen,
    DocKind.extracto => Ph.statement,
    DocKind.outro => Ph.file,
  };
}
