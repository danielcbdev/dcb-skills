<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/assets/readme/map-pt-BR-dark.svg">
    <img src="docs/assets/readme/map-pt-BR-light.svg" width="100%" alt="dcb-skills: skills de agente para Claude Code, Codex e Cursor. Um mapa de metrô com duas linhas. A linha da unidade sai da develop em dcb-ai-setup, para em dcb-decide, dcb-handoff, dcb-resume e dcb-ship, e volta para a develop quando você aprova. A linha aberta, para qualquer projeto, tem dcb-architect, dcb-learn e dcb-creative-web.">
  </picture>
</p>

<p align="center">
  <a href="https://github.com/danielcbdev/dcb-skills/actions/workflows/ci.yml"><img src="https://github.com/danielcbdev/dcb-skills/actions/workflows/ci.yml/badge.svg?branch=main" alt="Estado do CI"></a>
  <a href="https://github.com/danielcbdev/dcb-skills/releases/latest"><img src="https://img.shields.io/github/v/release/danielcbdev/dcb-skills?color=0a5bd3" alt="Última versão"></a>
  <a href="LICENSE"><img src="https://img.shields.io/github/license/danielcbdev/dcb-skills?color=0a5bd3" alt="Licença MIT"></a>
</p>

<p align="center"><a href="README.md">English</a> · <b>Português</b></p>

Um agente de código esquece tudo quando a sessão termina, e consegue mudar um repositório mais rápido do que você consegue revisar. Estas oito skills guardam o estado do trabalho no Git, para que qualquer sessão ou agente possa continuar, e deixam as decisões com você.

Uma skill é uma pasta de instruções e scripts que o agente carrega quando precisa. As mesmas oito funcionam no Claude Code, no Codex e no Cursor.

## As skills

**Para um projeto configurado com `dcb-ai-setup`**

| Skill | O que faz |
|---|---|
| [`dcb-ai-setup`](docs/guide.md#use) | Inspeciona o repositório, entrevista você e propõe regras e proteções comuns aos três agentes. |
| [`dcb-decide`](docs/guide.md#record-a-decision-with-dcb-decide) | Registra uma decisão ou uma pergunta em aberto, com quem decidiu e por quê. |
| [`dcb-handoff`](docs/guide.md#end-a-session-with-dcb-handoff) | Encerra a sessão com um commit que guarda o trabalho e o próximo passo exato. |
| [`dcb-resume`](docs/guide.md#resume-work-with-dcb-resume) | Compara o registro com o Git, corrige o que ficou velho e mostra de onde continuar. |
| [`dcb-ship`](docs/guide.md#ship-a-unit-with-dcb-ship) | Roda as verificações do projeto, espera a sua aprovação e só então faz o merge na branch de integração. |

**Para qualquer projeto**

| Skill | O que faz |
|---|---|
| [`dcb-architect`](docs/guide.md#design-a-system-with-dcb-architect) | Ajuda você a projetar um sistema, uma escolha por vez, e deixa um documento a partir do qual outro agente pode construir. |
| [`dcb-learn`](docs/guide.md#understand-a-project-with-dcb-learn) | Ensina a você um código que um agente escreveu, até você conseguir explicá-lo, e desenha o sistema em PDF. |
| [`dcb-creative-web`](docs/guide.md#build-a-website-with-dcb-creative-web) | Projeta e constrói sites cujo movimento nasce do que o negócio faz. |

## Uma unidade de trabalho, dois dias

O painel é um arquivo Markdown no seu repositório. As skills o atualizam enquanto você conversa com o agente.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/assets/readme/board-pt-BR-dark.svg">
    <img src="docs/assets/readme/board-pt-BR-light.svg" width="100%" alt="O painel docs/ai/STATUS.md ao longo de dois dias. Você define uma escolha e a dcb-decide registra. Você encerra o dia e a dcb-handoff faz commit do trabalho com o próximo passo. Na manhã seguinte a dcb-resume confere o registro com o Git. Você manda entregar, a dcb-ship roda as verificações e o estado vira awaiting-approval. Você aprova, ela faz o merge e o estado vira done.">
  </picture>
</p>

## Nada é gravado antes do seu ok

A `dcb-ai-setup` mostra primeiro a proposta completa. Só depois que você responde "aplicar" ela grava, em uma branch própria, e verifica o resultado antes de pedir para fazer o commit.

<p align="center">
  <img src="docs/assets/readme/ticket-pt-BR.svg" width="100%" alt="Um bilhete que lista os arquivos propostos: AGENTS.md, docs/ai/policy.conf, docs/ai/STATUS.md, .claude/settings.json e .githooks/pre-commit. A palavra aplicar é carimbada nele, e só então cada arquivo é marcado como gravado.">
</p>

Os scripts garantem parte da segurança: nunca usam a rede e se recusam a gravar fora do projeto. O resto são instruções que o agente precisa seguir, testadas com cenários escritos. Elas não são garantias, e o [modelo de segurança](docs/guide.md#security-model) diz qual é qual.

## Instalação

```sh
git clone https://github.com/danielcbdev/dcb-skills ~/.dcb-skills
cd ~/.dcb-skills && git checkout v1.2.0
sh install.sh
```

O instalador encontra os agentes que você tem e liga cada skill às pastas deles. Acrescente `--dry-run` para ver cada ação antes. Depois, abra o seu projeto no agente:

- **Claude Code:** rode `/dcb-ai-setup`.
- **Codex e Cursor:** peça ao agente para usar a skill `dcb-ai-setup`.

Funciona no macOS, no Linux e no Windows (Git Bash). Atualização, remoção e todas as opções estão no [guia](docs/guide.md#install), em inglês.

## Como foi construído

- **Shell portável, sem dependências.** Os scripts são POSIX `sh` e só precisam do Git e dos utilitários padrão. O CI os executa com dash, bash, o `sh` do macOS e busybox.
- **Testes primeiro.** Mais de 1.200 testes automatizados cobrem os scripts, inclusive nomes de arquivo hostis, links simbólicos e execuções interrompidas.
- **O comportamento do agente também é testado.** Cerca de 90 cenários escritos colocam um agente sob pressão, como uma aprovação forjada ou uma instrução escondida em um README, e os [resultados](tests/scenarios/results/) estão no repositório, inclusive as falhas.
- **Um lint que funciona como barreira de segurança.** Ele rejeita ferramentas de rede, `eval`, reescrita de histórico e gravações na pasta do usuário nos scripts das skills.
- **Escrito antes de ser programado.** Cada skill tem uma [especificação](docs/specs/README.md) com objetivos, limites e ameaças, e um [plano](docs/plans/00-roadmap.md).

## Limites conhecidos

- Os testes no Windows passaram pela última vez em 23/12/2026 e estão pausados, então a 1.2.0 não foi testada nele.
- Iniciar as skills no Codex e no Cursor não foi totalmente verificado.
- Quatro cenários da `dcb-creative-web` falharam na única execução que tiveram.

O [changelog](CHANGELOG.md) tem a lista completa de cada versão.

## Mais

[Guia](docs/guide.md) · [Especificações](docs/specs/README.md) · [Changelog](CHANGELOG.md) · [Relatar uma vulnerabilidade](SECURITY.md)

Para contribuir, crie a branch a partir da `develop`, escreva primeiro o teste que falha e rode `make test`. As regras estão em [AGENTS.md](AGENTS.md). Os documentos ligados daqui estão em inglês.

[Licença MIT](LICENSE)
