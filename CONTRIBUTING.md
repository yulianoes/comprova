# Colaborar no Comprova

Toda a ajuda conta: código, testes, correcções de texto ou informação fiscal com fonte.

## Por onde começar

- **Android:** compilar e testar num aparelho real. Ainda não foi feito.
- **IRPS:** confirmar prazos, isenções e limites com a lei publicada ou a AGT.
- **iPhone e iPad:** experimentar em modelos diferentes e relatar o que falhar.
- **Acessibilidade:** leitor de ecrã e letra grande.

## Propor uma alteração

1. Para algo grande, abre primeiro uma *issue*, para combinarmos o caminho.
2. Faz um *fork* e cria um ramo: `git checkout -b corrige-prazo`.
3. Altera o código e junta um teste quando mudares o comportamento.
4. Confirma que passa:

   ```bash
   dart format lib test
   flutter analyze
   flutter test
   ```

5. Abre um *pull request* a explicar o que mudou e porquê. Se mexeste num ecrã, junta uma imagem.

O Yuliano Silva revê cada proposta e decide o que entra.

## Regras do projecto

- **Sem internet.** A app não envia dados para lado nenhum: nada de servidores, estatísticas ou publicidade.
- **Nada em claro no disco.** Registos e documentos ficam sempre cifrados.
- **Informação fiscal com fonte.** Indica a lei, o artigo ou a ligação. O que não estiver confirmado fica "Por confirmar".
- **Texto em português europeu**, curto e directo.
- **Ícones Phosphor**, os que já estão em `lib/core/icons.dart`.

## Dados pessoais

Nunca publiques comprovativos, NIF, PIN, códigos de recuperação nem ficheiros `.cofre` reais. Usa sempre dados fictícios, também nas imagens.

## Falhas de segurança

Não as descrevas numa *issue* pública. Segue o [SECURITY.md](SECURITY.md).

## Licença das contribuições

Ao enviares uma contribuição, confirmas que a podes ceder e aceitas que fique sob a [GPL-3.0](LICENSE). Autorizas também o Yuliano Silva a distribuir a app, com a tua contribuição, na App Store, no Google Play e noutras lojas, segundo as condições dessas lojas. Os direitos de autor do que escreveste continuam a ser teus.
