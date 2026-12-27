# Uso do Claude

Um widget para Windows que mostra as suas barras de uso do Claude por cima de qualquer programa.

**Alt+Q** abre e fecha, de qualquer janela.

## Como usar

1. Baixe o projeto em **Code > Download ZIP** e extraia numa pasta fixa, como `Documentos\UsoClaude`.
2. Dê dois cliques em `uso-claude.cmd`. Na primeira vez ele monta o programa no seu PC, com o compilador que já vem no Windows, e leva alguns segundos a mais. Se o Windows avisar que o arquivo veio da internet, clique em **Mais informações > Executar assim mesmo**.
3. Na primeira vez abre a página do Claude: entre na sua conta e feche a janela.
4. Aperte **Alt+Q**.

No widget:

- arraste por qualquer parte para mudar de lugar;
- os botões de cima atualizam, abrem a página inteira e fecham;
- o botão direito abre o menu, que também está no ícone perto do relógio: **Atalho** (Alt+Q, F9, Pause ou Ctrl+Alt+U), **Tamanho**, **Iniciar com o Windows** e **Sair**.

## Se aparecer outra coisa no lugar das barras

- **Saiu da conta:** clique em **Abrir a página inteira** (a seta) e entre de novo.
- **O Claude mudou a página:** segure **Ctrl** e gire a roda do mouse em cima do widget até as barras voltarem. **Restaurar o corte** desfaz.

## O que ele faz e o que não faz

- Abre `claude.ai/new#settings/usage` no Edge (ou no Chrome, se não houver Edge), num perfil separado e fora da tela. O Windows espelha no widget só o pedaço das barras, o mesmo recurso das miniaturas da barra de tarefas.
- Não lê a página, a senha, os cookies nem os números. Os [termos da Anthropic](https://www.anthropic.com/legal/consumer-terms) não permitem acesso automatizado ao Claude sem chave de API ou autorização.
- Não atualiza sozinho em intervalos. A página recarrega quando você abre o widget ou clica em atualizar.
- Depois de fechar o widget, o navegador fica pronto por 10 minutos para reabrir na hora, e então sai da memória. Para ele sair logo, desmarque **Abrir mais rápido** no menu.
- Não aparece por cima de jogos em tela cheia exclusiva.

## Atualizar

Baixe o ZIP de novo e abra o `uso-claude.cmd`. Ele troca a versão que estiver rodando.

## Remover

Desmarque **Iniciar com o Windows**, clique em **Sair** e apague a pasta do projeto e `%LOCALAPPDATA%\UsoClaude`.
