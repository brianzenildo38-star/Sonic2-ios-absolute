# Sonic 2 Absolute — port comunitário para iOS

Projeto de engenharia para adaptar o motor RSDKv4 e o Sonic 2 Absolute ao iPhone. **Ainda não há IPA funcional.**

O objetivo é uma versão completa com controles de toque, suporte a controle físico, salvamentos, importação de mods e menu para ativar/desativar mods.

## Estado atual

- Os arquivos do Team Forever enviados incluem um instalador Android, um pacote ModOnly com scripts/recursos do Absolute e um `Data.rsdk` fornecido pelo usuário.
- Foi encontrado um fork comunitário do RSDKv4 com carregador de mods e uma organização de pastas compatível com Sonic 2 Absolute.
- O projeto Xcode iOS legado desse fork está desatualizado e não compila diretamente com a árvore de fontes atual: há referências a arquivos ausentes, faltam dependências iOS e o projeto não inclui o `ModAPI.cpp` atual.
- O arquivo `Data.rsdk` fornecido tem assinatura `RSDKvB`, mas seus hashes diferem do arquivo Android de referência documentado pelo port Vita. A compatibilidade precisa ser testada; isso não significa, por si só, que o arquivo esteja inválido.

## Documentação técnica

Consulte [IOS_PORTING_STATUS.md](IOS_PORTING_STATUS.md) para a auditoria completa, os arquivos verificados, as dependências ausentes e o plano de implementação.

## Privacidade e distribuição

Este repositório deve permanecer privado enquanto contiver arquivos de trabalho do usuário. Não enviar o `Data.rsdk`, APKs originais ou outros assets de jogo para um repositório público. O IPA só será chamado de completo depois de iniciar o Sonic 2 Absolute e validar controles, áudio, salvamentos e mods em um iPhone.
