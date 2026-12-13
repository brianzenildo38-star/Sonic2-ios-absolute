# Auditoria de referências iOS para Sonic 2 Absolute

Data da auditoria: 13/12/2026

## Referência examinada

- Repositório: https://github.com/123TOSG/RSDKv4-Decompilation-iOS
- Workflow: `.github/workflows/ios.yml`
- Projeto Xcode: `RSDKv4 ios.xcodeproj`
- Licença: `LICENSE.md` (RSDKv3/v4 Decompilation Source Code License v2)

## O que foi confirmado

A referência demonstra uma configuração nativa iOS ARM64 para RSDKv4, inicialização SDL por `SDL_UIKitRunApp`, empacotamento de IPA sem assinatura e uso de SDL2 com dependências de áudio/vídeo. O nosso port já possui equivalentes próprios: ponto de entrada UIKit/SDL, projeto XcodeGen, compilação ARM64, SDL2.framework e empacotamento de IPA.

## Por que não copiar o workflow inteiro

O workflow público examinado define explicitamente:

- `RETRO_USE_MOD_LOADER=0`, desativando o carregador de mods;
- stubs para símbolos de ModAPI ausentes;
- um `Data.rsdk` vazio apenas para satisfazer uma etapa do projeto Xcode.

Essas escolhas podem permitir compilar uma variante simples do engine, mas não servem como base direta para o objetivo deste projeto: Sonic 2 Absolute com ModAPI e carregamento de mods. Copiar essas opções faria o IPA compilar enquanto removeria justamente uma função necessária.

## Decisão técnica

Não transplantar o workflow ou os stubs dessa referência. Manter a implementação atual que compila o ModAPI real, preserva o carregador de mods e importa os dados privados do usuário para Documents sem sobrescrever saves. Reaproveitar apenas as práticas gerais confirmadas: alvo iOS ARM64, SDL UIKit entry point, dependências estáticas e IPA não assinado.

## Regras da licença consultada

A licença da decompilação permite copiar e modificar o código sob condições, incluindo manter a licença e os créditos, não usar comercialmente e não redistribuir assets de jogo que não estejam no repositório. Ela também exige que executáveis pré-compilados fornecidos a terceiros tenham o DLC desativado por padrão. Não publicar Data.rsdk ou conteúdo protegido do jogo.

## O que ainda precisa de teste real

A compilação bem-sucedida não prova execução no iPhone. Ainda é necessário instalar no aparelho, iniciar o jogo com os arquivos próprios, carregar fases, testar controles, áudio, saves e ativação do mod Sonic 2 Absolute.
