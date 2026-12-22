# Cryptobj

Aplicación **Android** y **Windows** para crear notas de texto cifradas localmente.

## Seguridad

- Cada nota es un archivo **`.enote`** (JSON) con:
  - **Argon2id** para derivar la clave desde su contraseña.
  - **AES-256-GCM** para el contenido y para la clave de datos (DEK).
- Si alguien copia el archivo **sin su contraseña**, no puede leer el texto.
- **Huella / PIN / patrón del dispositivo**: guarda solo la DEK en el almacén seguro del sistema (Android Keystore / Windows). **No** va dentro del `.enote`.

## Requisitos

- Flutter SDK (en este equipo: `C:\dev\flutter`)
- Android: SDK 36 recomendado (`flutter doctor`)
- Windows: Visual Studio Build Tools

## Ejecutar

```bash
cd C:\dev\apps\cryptobj
flutter pub get
flutter run -d windows
flutter run -d android
```

## Compilar

```bash
flutter build apk --release
flutter build windows --release
```

## Ubicación de archivos

- **Android:** `app_flutter/cryptobj/*.enote` (almacenamiento privado de la app).
- **Windows:** `%APPDATA%\com.nombre_usuario\Cryptobj\cryptobj\*.enote` (carpeta de datos de la app; evita el bloqueo de "Acceso controlado a carpetas" sobre Documentos).

## Licencia

[MIT](LICENSE)

## Nota

La carpeta antigua `notas_cifradas` puede eliminarse manualmente cuando no esté en uso por el IDE.
