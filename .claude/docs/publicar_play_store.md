# Publicar Skipster en Play Store (`skipster.aab`)

## 1. Llave de subida (una sola vez) — HECHO el 2026-12-03

Ya existe: `~/.skipster/upload-keystore.jks` (alias `upload`, contraseña en `~/.skipster/credenciales.txt`, permisos 600) y `android/key.properties` apunta a ella. SHA-256 del certificado de subida:
`C8:DE:06:A6:45:22:B0:14:BE:EB:33:E0:B2:4F:0E:0B:56:37:A5:47:4D:A7:45:FB:B1:F7:60:44:22:2D:25:6E`.
**Respalda `~/.skipster/` fuera de esta computadora.** Para recrearla desde cero:

```bash
keytool -genkey -v -keystore ~/skipster-upload.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload
```

Guarda el `.jks` y sus contraseñas fuera del repo y con respaldo: si se pierden hay que pedir a Google un reseteo de la llave de subida.

Crea `frontend/skipster_app/android/key.properties` (está en `.gitignore`):

```properties
storePassword=<contraseña del keystore>
keyPassword=<contraseña de la llave>
keyAlias=upload
storeFile=/home/esteban/skipster-upload.jks
```

`android/app/build.gradle.kts` lo lee solo; sin ese archivo el release se firma con la llave debug (Play Store lo rechaza).

## 2. Antes de cada subida

- Sube la versión en `pubspec.yaml`: `version: 1.0.1+2` (el número después de `+` debe aumentar en cada subida).

## 3. Compilar

```bash
cd frontend/skipster_app
flutter build appbundle --release \
  --dart-define=API_URL=https://skipster.eviniegra.qzz.io \
  --dart-define=PUBLIC_URL=https://skipster.eviniegra.qzz.io
cp build/app/outputs/bundle/release/app-release.aab ../../play_store/skipster.aab
```

Comprobar que quedó firmado con la llave de subida (no con la debug):

```bash
keytool -printcert -jarfile ../../play_store/skipster.aab | grep -E "Owner|SHA256"   # debe ser CN=Skipster y la huella de arriba
```

## 4. En Play Console

- App nueva → activar **Play App Signing** (Google guarda la llave final; tú firmas con la de subida).
- `applicationId` actual: `dev.skipster.skipster_app`. **No se puede cambiar después de la primera publicación.**
- Requisitos de la ficha: ícono 512×512, gráfico destacado 1024×500, capturas, URL de política de privacidad, clasificación de contenido y formulario de seguridad de datos (la app usa internet; guarda nombres de jugadores y playlists).
- Cuentas personales nuevas: prueba cerrada con 12+ testers durante 14 días antes de producción.

## Ficha, gráficos y formularios

Todo está en `play_store/`: `ficha_play_store.md` (textos, clasificación, seguridad de datos, público objetivo), `icono_512.png`, `grafico_destacado_1024x500.png` y 6 capturas 1080×1920. Política de privacidad publicada en https://skipster.eviniegra.qzz.io/privacy.html (`frontend/skipster_app/web/privacy.html`). Las capturas se regeneran con `STORE=1 node backend/test/e2e-browser/three-browsers.mjs B` (escala ×2.5).
