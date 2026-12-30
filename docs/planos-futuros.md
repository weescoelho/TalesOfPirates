# Planos futuros

Objetivo do projeto: transformar Tales of Pirates num jogo **single player**, rodando localmente.

Nada aqui está implementado. As observações vêm da leitura do código e servem de ponto de partida.

## Ferramenta de GM dentro do jogo

Fazer pela interface do jogo o que hoje exige digitar os [comandos de GM](comandos-gm.md).

- **Ideia:** uma janela com teleporte, busca de itens, exp, ouro, skills, invocação e modo deus.
- **Onde mexer:** as janelas do cliente são definidas em `Client/scripts/lua/forms/`. A ferramenta pode enviar os comandos que já existem, sem mudar o servidor no começo.
- **Dados:** nomes e IDs para a busca estão em `databases/gamedata.sqlite`.
- **Antes de começar:** testar os comandos no jogo e marcar em `comandos-gm.md` os que funcionam.

## Tradução completa do jogo

Traduzir todo o texto do inglês para o português.

| Onde está o texto | O que tem |
|---|---|
| `gamedata.sqlite`, tabela `language_strings` | 2.189 mensagens do cliente e do servidor, com coluna de idioma |
| `gamedata.sqlite`, outras tabelas | 6.337 itens, 1.650 personagens e monstros, 411 skills, 194 efeitos de status, 255 áreas e 26 textos de ajuda |
| `Client/scripts/lua/forms/` | Textos das janelas |
| `server/GameServer/resource/script/MisScript/` | Diálogos de NPC e missões, escritos dentro dos scripts Lua |

Pontos a resolver:

- **Idioma do servidor:** o cliente lê o idioma do `system.ini`, mas o GameServer usa `"english"` fixo em `GameSMain.cpp`.
- **Tabelas sem idioma:** itens, skills e personagens têm uma coluna só de nome. É preciso decidir entre substituir o inglês ou guardar as traduções à parte.
- **Nomes usados como chave:** verificar se scripts ou código procuram NPCs, monstros e itens pelo nome antes de traduzi-los.
- **Marcações:** preservar `{}`, `<t>`, `<n>` e similares dentro dos textos.
- **Acentos:** confirmar que aparecem certo no jogo, incluindo os que vêm dos scripts do servidor.

Sugestão de ordem: interface e mensagens, depois itens e skills, e por último diálogos e missões, que são a maior parte do trabalho.

## Companheiros (bots)

1. **Mascote de combate:** um monstro aliado que segue o jogador e ataca o alvo dele. A IA dos monstros já é em Lua (`server/GameServer/resource/script/ai/`) e tem lógica para seguir um dono (`ai_host`).
2. **Curandeiro:** o mascote com cura no momento certo.
3. **Personagem completo:** com classe, equipamento e skills, entrando no grupo. Exige mudanças no GameServer em C++.

## Balanceamento para um jogador

Ajustar exp, drop, dificuldade dos chefes e conteúdo que exige grupo.

## Instalador

Gerar um `Setup.exe` para uso próprio, que instale tudo, prepare o banco e crie o atalho do jogo. Hoje esses passos são feitos por `local/top.cmd`.
