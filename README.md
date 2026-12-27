# Uso do Claude

Mostra a página oficial de uso do Claude numa janelinha que fica por cima de qualquer programa no Windows.

**Alt+Q** abre e fecha, de qualquer janela. Para trocar por F9, Pause ou Ctrl+Alt+U, clique com o botão direito no ícone perto do relógio e escolha **Atalho**.

## Como usar

1. Baixe o projeto em **Code > Download ZIP** e extraia numa pasta fixa, como `Documentos\UsoClaude`.
2. Dê dois cliques em `uso-claude.cmd`. Se o Windows avisar que o arquivo veio da internet, clique em **Mais informações > Executar assim mesmo**.
3. Entre na sua conta do Claude na janela que abrir. É só na primeira vez.

Clique com o botão direito no ícone perto do relógio para **Iniciar com o Windows** ou **Sair**. Para mudar de lugar, arraste a barrinha de cima. Para mudar o tamanho, use **Tamanho** no mesmo ícone. A janela volta sempre onde você a deixou.

## O que ele faz e o que não faz

- Abre `claude.ai/new#settings/usage` no Edge (ou no Chrome, se não houver Edge), num perfil separado do seu navegador normal.
- Não lê a página, a senha, os cookies nem os números. Quem mostra o uso é o próprio site.
- A página recarrega cada vez que você abre a janela. Com ela aberta, os números podem ficar parados.
- Não aparece por cima de jogos em tela cheia exclusiva.

Ele não mostra o uso num painel próprio porque os [termos da Anthropic](https://www.anthropic.com/legal/consumer-terms) não permitem acesso automatizado ao Claude sem chave de API ou autorização.

## Remover

Desmarque **Iniciar com o Windows**, clique em **Sair** e apague a pasta do projeto e `%LOCALAPPDATA%\UsoClaude`.
