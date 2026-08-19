ESTOQUE MOBILE V2 ESTÁVEL

Esta é a versão consolidada da V2.

CORREÇÕES INCORPORADAS
- file_picker atualizado permanentemente para 12.0.0.
- Mantém o mesmo banco estoque.db da V1.
- Migração de banco sem apagar dados.
- Importação .XLS e .XLSX.
- Scanner ao vivo.
- Modo Unitário +1.
- Busca por nome/código/código de barras.
- Confirmação ao alterar produto já contado.
- Andamento e mapa final.
- Histórico.
- Exportar backup.
- Script para gerar APK release.

PARA GERAR O APK DEFINITIVO
1. Abra GERAR_APK.bat.
2. Aguarde terminar.
3. O APK ficará em:
   build\app\outputs\flutter-apk\app-release.apk

ATUALIZAÇÃO
- NÃO desinstale o app atual.
- Instale o APK por cima para preservar os dados.

ESTOQUE MOBILE V2 CORRIGIDA

PRINCIPAL CORREÇÃO
- Esta V2 volta a usar o MESMO banco da V1: estoque.db.
- O banco é atualizado da versão 1 para a versão 2 com onUpgrade.
- A migração não apaga produtos, inventários, contagens nem histórico.
- NÃO desinstale a V1 antes de instalar esta versão.

RECURSOS
- Importa .XLS e .XLSX diretamente.
- Scanner ao vivo.
- Modo Unitário +1.
- Busca por nome, código ou código de barras.
- Confirmação ao alterar produto já contado.
- Andamento e mapa final com filtros.
- Histórico de inventários.
- Botão EXPORTAR BACKUP.
- GERAR_APK.bat para criar APK release.

BACKUP
O botão EXPORTAR BACKUP copia o banco e abre o compartilhamento do Android.
Você pode guardar o arquivo no Drive, em Arquivos, enviar para outro aparelho etc.

ATUALIZAR DA V1
1. NÃO desinstale a V1.
2. Extraia esta pasta.
3. Rode PREPARAR_V2.bat.
4. Conecte o mesmo celular.
5. Rode flutter run -d ID_DO_CELULAR.
6. O app deve atualizar por cima e manter os dados.

APK
Depois de testar:
- rode GERAR_APK.bat
- arquivo: build\app\outputs\flutter-apk\app-release.apk
