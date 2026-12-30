# Comandos de GM

Levantados pela leitura do código. **Ainda não foram testados no jogo**, exceto quando indicado.

Fontes: `sources/Server/GameServer/src/Character/CharacterSuperCmd.cpp` (prefixo `&`), `server/GameServer/Addons/chathandler.lua` (prefixo `/`) e `server/GameServer/cmd.cfg` (nomes dos comandos `&`).

## Como usar

- Entre com a conta `admin` (nível de GM 99) e digite no **chat local**.
- Um espaço depois do comando; vírgula **sem espaço** entre os argumentos. Nomes com espaço funcionam: `&kill Sand Bandit,20`.
- Os comandos diferenciam maiúsculas de minúsculas. Use minúsculas.
- Espere 1 segundo entre mensagens (`say_interval` do `GameServer00.cfg`).
- Os comandos com `/` exigem o número exato de argumentos e o inventário destravado.

Os IDs de itens, skills e monstros estão em `databases/gamedata.sqlite` (tabelas `items`, `skills` e `characters`).

## Níveis

O nível fica em `GameDB.dbo.account.jmes` e é lido no login.

| Nível | Libera |
|---|---|
| 1 | `&move`, `&notice`, `&hide`, `&unhide`, `&goto` |
| 2 | também `&mute` e `&kick` |
| 29 | `/buff` |
| 99 | todo o resto |

Com nível 99, os comandos `&` dependem ainda de `gmcmd` (dias da semana permitidos) e, na maioria dos que alteram o personagem, de `supercmd = 1`. Os dois já vêm ligados no `GameServer00.cfg`.

## Mais úteis para jogar sozinho

| Objetivo | Exemplo |
|---|---|
| Modo deus (repetir desliga; não funciona no mar) | `/buff` |
| Curar | `&attr 1,999999` |
| Teleportar | `&move 2222,2888,garner` |
| Ganhar item | `&make 1849,10` |
| Ganhar ouro | `&addmoney 1000000` |
| Ganhar exp (do zero ao nível 60) | `&addexp 37746418` |
| Velocidade | `&attr 69,1000` |
| Invocar monstro por 60 s | `&summon 45,60000` |
| Abrir o banco | `/bank` |

## Movimento e moderação

| Comando | Efeito |
|---|---|
| `&move x,y[,mapa]` | Teleporta. Use no máximo 3 argumentos: com 4 há um bug |
| `&goto jogador` | Vai até o jogador |
| `&call jogador` | Traz o jogador até você |
| `&hide` / `&unhide` | Fica invisível / visível |
| `&notice texto` | Aviso global |
| `&scroll texto` | Aviso rolante |
| `&mute jogador,tempo` | Silencia (unidade do tempo não confirmada) |
| `&kick jogador[,tempo]` | Expulsa (unidade do tempo não confirmada) |
| `&qcha jogador` | Mostra mapa, posição e ID |
| `&qitem jogador` | Mostra o inventário |

## Personagem

| Comando | Efeito |
|---|---|
| `&addexp valor` | Soma exp e sobe de nível |
| `&addlifeexp valor` | Soma exp de vida |
| `&addsailexp valor` | Soma exp de navegação |
| `&addmoney valor` | Soma ouro (teto de 2.000.000.000) |
| `&addimp valor` | Soma cristais |
| `&skill id,nível[,0]` | Aprende skill. O `0` final desliga a checagem de limites (`bLimit`) |
| `&attr idAttr,valor[,worldID]` | Define um atributo |
| `&seeattr worldID,idAttr` | Mostra um atributo |

IDs para `&attr`: 0 nível, 1 HP, 2 SP, 6 pontos de atributo, 7 pontos de skill, 50 STR, 51 DEX, 52 AGI, 53 CON, 54 STA, 69 velocidade. Evite 25 a 46, que são recalculados. Para subir de nível, prefira `&addexp`: o `&attr 0` pula a rotina que dá os pontos.

## Itens

| Comando | Efeito |
|---|---|
| `&make idItem,qtd[,tipo]` | Cria item na mochila. Quantidade acima de 100 vira 10 |
| `&delitem id,qtd,deTipo,deSlot,paraTipo,forçar` | Remove item. Exige os 6 argumentos |
| `&forge níveis[,slot]` | Refina item da mochila |
| `&itemattr local,slot,idAttr,valor` | Altera atributo do item. Local: 1 equipado, 2 mochila |
| `&setexpiration local,slot,segundos` | Define validade. 0 remove |
| `&itemvalid slot,0 ou 1` | Invalida / valida item |
| `&addkb slots[,worldID]` | Aumenta a mochila |
| `/clear n` | **Apaga** os itens dos n primeiros slots |
| `/getcrystals` | Dá 9999 cristais |
| `/senditem jogador,id,qtd,qualidade` | Envia item a um jogador |

## Monstros

| Comando | Efeito |
|---|---|
| `&summon idMonstro[,vida_ms[,tipoIA]]` | Invoca um monstro |
| `&summonex idMonstro[,qtd[,0 ou 1[,tipoIA]]]` | Invoca vários |
| `&kill nome[,raio[,qtd]]` | Remove monstros pelo nome exato (raio padrão 8) |
| `/summon idMonstro,qtd` | Invoca na sua posição. Prefira `&summon`: este pode usar outro mapa |

## Janelas

| Comando | Abre |
|---|---|
| `/bank` | Banco |
| `/forge`, `/socket`, `/fusion`, `/strengthening`, `/upgrade`, `/recharge`, `/extract`, `/combine` | Janelas de melhoria de item |
| `/fairy` | Fada |
| `/lottery` | Loteria |

## Missões

| Comando | Efeito |
|---|---|
| `&addmission mid,sid` | Adiciona missão |
| `&clearmission id` / `&delmission id` | Cancela / limpa missão |
| `&misclear` | Limpa **todas** as missões |
| `&setrecord id` / `&clearrecord id` | Marca / limpa registro de missão |
| `&setflag id,flag` / `&clearflag id,flag` | Marca / limpa flag de missão |

## Desenvolvimento

| Comando | Efeito |
|---|---|
| `&updateall` | Recarrega os scripts |
| `&misreload` | Recarrega NPCs e missões |
| `&reload_ai` | Recarrega o SDK de IA |
| `&missdk` | Recarrega o SDK de missões |
| `&reload characterinfo`, `skillinfo` ou `iteminfo` | Recarrega a tabela |
| `&reloadcfg arquivo` | Recarrega `[Guild]` e `[Corsairs]` do `.cfg` |
| `&lua código` | Executa Lua neste GameServer |
| `&harmlog=1` / `&harmlog=0` | Liga / desliga o log de dano |
| `&isblock` | Diz se a posição é bloqueada |
| `&gamesvrstop segundos` | Desliga o servidor com contagem |
| `$$ game_status` | Mostra o status (não exige GM) |

## Com problema no código

| Comando | Situação |
|---|---|
| `/setgm`, `/givecrystals`, `/takecrystals`, `/banplayer` | Chamam funções que não existem |
| `/make`, `/give`, `/ban` | Provavelmente quebrados |
| `/gmforge` | O nível da terceira gema chega vazio |
| `&pet` | Ignora o argumento e usa ID 0 |
| `&relive` | Não faz nada, só grava log |
