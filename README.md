<p align="center">
  <img src="assets/brand/icon.png" width="112" alt="Ícone do Comprova">
</p>

<h1 align="center">Comprova</h1>

<p align="center">
  Guarda os teus comprovativos bancários e prepara o IRPS de Angola.<br>
  Sem internet, sem servidor e com tudo cifrado no telemóvel.
</p>

<p align="center">
  <img src="docs/ecras/registos.png" width="23%" alt="Lista de registos com os movimentos por explicar">
  <img src="docs/ecras/novo-registo.png" width="23%" alt="Novo registo com valor, documentos e motivo">
  <img src="docs/ecras/irps.png" width="23%" alt="Vista do IRPS com prazos e rendimentos">
  <img src="docs/ecras/escuro.png" width="23%" alt="Lista de registos no tema escuro">
</p>

<p align="center"><sub>Os nomes e valores das imagens são fictícios.</sub></p>

## Porquê

Com o IRPS, convém saber explicar cada entrada de dinheiro na conta. O Comprova junta, no mesmo registo, o valor, a data, o motivo e os documentos que o provam, e mostra o que ainda falta.

## O que faz

- **Registos:** salários, depósitos, transferências e despesas, com fotografia, imagem ou PDF.
- **Provas em falta:** cada tipo de movimento indica os documentos recomendados.
- **IRPS:** prazos, rendimentos por categoria e despesas que podem contar.
- **Alertas:** prazos, provas em falta, registo do mês e cópia de segurança, sem valores nem nomes no texto.
- **Dossiê anual:** um ZIP com PDF, CSV e documentos para entregar ao contabilista.
- **Cópia de segurança:** um ficheiro `.cofre` cifrado com uma frase-passe tua.
- **Aparência:** tema claro, escuro, preto total e cinco cores.

> [!IMPORTANT]
> O Comprova não calcula o imposto a pagar e não substitui a lei, a AGT nem um contabilista. Os parâmetros fiscais vêm marcados "Por confirmar" e podem ser editados na app.

## Segurança

Para abrir a app são precisos o PIN de 6 dígitos **e** a verificação facial, quando está activa.

| Peça | Protecção |
|---|---|
| Chave de dados | 256 bits, aleatória, só em memória enquanto a app está aberta |
| Abertura diária | Argon2id sobre o PIN, mais um segredo do Keychain protegido por Face ID |
| Recuperação | Código de 24 caracteres (120 bits), mostrado uma só vez |
| Base de dados | SQLite3MultipleCiphers; a app recusa abrir sem cifra |
| Documentos | AES-256-GCM, um ficheiro por documento |
| Tentativas | Pausa a partir da 5.ª falha, de 30 segundos a 2 horas |

- Se o Face ID for reposto no telemóvel, o segredo perde-se de propósito. Entra-se com o código de recuperação.
- O dossiê e os documentos partilhados saem **sem cifra**. Só a cópia `.cofre` sai cifrada.
- O código não passou por uma auditoria de segurança independente.

## Instalar

Precisas de um Mac com Xcode, de Flutter 3.47 ou superior e de internet na primeira compilação, que descarrega a versão do SQLite com cifra.

```bash
git clone https://github.com/yulianoes/comprova.git
cd comprova
flutter pub get
open ios/Runner.xcworkspace
```

No Xcode, em **Runner > Signing & Capabilities**, escolhe a tua equipa e muda o **Bundle Identifier** para um teu. Depois, com o iPhone ligado:

```bash
flutter run --release
```

Com uma conta Apple gratuita, a assinatura dura 7 dias. Depois disso a app não abre até correres `flutter run --release` outra vez, e os registos mantêm-se. **Não apagues a app do iPhone:** isso elimina os registos. Faz antes uma cópia cifrada nas Definições.

No simulador, activa primeiro a biometria no menu **Face ID > Enrolled**. O simulador não impõe o rosto no Keychain, por isso é a própria app que o pede.

## Testes

```bash
flutter analyze
flutter test
```

Os testes cobrem a cifra em disco, o PIN e os bloqueios, a recuperação, as cópias, as regras do IRPS, as máscaras, os alertas, o contraste e os ecrãs principais.

## Organização

```
lib/
  core/       tema, formatos, máscaras e ícones
  security/   cofre, criptografia e Keychain
  data/       modelos, base de dados, cópias e dossiê
  domain/     regras do IRPS e dos alertas, sem interface
  ui/         ecrãs
  session.dart   sessão e bloqueio automático
test/         testes automáticos
```

Feito com Flutter, Riverpod, go_router e SQLite.

## Estado

- **iOS:** corre no iPhone e no simulador.
- **Android:** configurado, mas ainda não compilado.
- Os valores são só em kwanzas.
- O prazo de pagamento não conta os feriados.

## Colaborar

O Comprova aceita colaboração. Procuramos sobretudo ajuda para testar no Android e confirmar as regras do IRPS com a lei.

- Lê o [guia de colaboração](CONTRIBUTING.md).
- [Comunica um erro ou sugere uma melhoria](https://github.com/yulianoes/comprova/issues/new/choose).
- Para falhas de segurança, segue o [SECURITY.md](SECURITY.md).

## Autor e licença

Criado por **Yuliano Silva** ([@yulianoes](https://github.com/yulianoes)).

Copyright © 2027 Yuliano Silva. Licença [GPL-3.0](LICENSE): podes usar, estudar e modificar o código. Se distribuíres a app ou uma versão alterada, tens de manter os avisos de autor, indicar o que mudaste e disponibilizar o código sob a mesma licença.

O tipo de letra Archivo (OFL) e os ícones Phosphor (MIT) mantêm as suas licenças, em [`assets/fonts`](assets/fonts).
