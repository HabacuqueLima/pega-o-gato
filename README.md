# Pega o Gato! Corrida na Marina

![Capa do jogo](capa.png)

Um cachorro corre atrás de um gato por cima dos barcos de uma marina, com visual de desenho animado.

- São 5 fases, da manhã até a noite, e o gato começa 10% mais rápido a cada uma.
- Cada osso coletado deixa o gato 2% mais lento.
- São 5 vidas por fase. Quem cai na água 5 vezes na mesma fase volta para a fase 1.
- Pegando o gato nas 5 fases, aparece o final na fogueira.

## Versão web

Abra o `index.html` no navegador. Não precisa instalar nada.

| Ação | Celular | Teclado |
|---|---|---|
| Trocar de barco | Deslizar para os lados | Setas esquerda e direita, ou A e D |
| Pular | Tocar ou deslizar para cima | Seta para cima, W, espaço ou Enter |
| Abaixar | Deslizar para baixo | Seta para baixo ou S |
| Ligar e desligar o som | Botão de alto-falante | M |

## Versão para portáteis (PortMaster / Knulli)

A pasta `portmaster/` tem o jogo reescrito em LÖVE 11.5. Ainda não foi testado em um aparelho de verdade.

1. Confira se o PortMaster está instalado.
2. Copie o conteúdo de `portmaster/` (`Pega o Gato.sh` e a pasta `pegaogato`) para `/userdata/roms/ports/`.
3. Atualize a lista de jogos e abra **Ports > Pega o Gato**.

| Botão | Ação |
|---|---|
| Direcional ou analógico | Troca de barco, pula (cima) e abaixa (baixo) |
| L1 / R1 | Troca de barco |
| A, B ou X | Pula e confirma |
| Y | Abaixa |
| SELECT | Liga e desliga o som |
| SELECT + START | Sai do jogo |

Para gerar o pacote de instalação:

```sh
cd portmaster && zip -r ../pegaogato.zip .
```

A fonte DejaVu usada no port tem licença própria, em `portmaster/pegaogato/licenses/`.
