# Trufi Cochabamba App

Esta es la aplicación oficial de Trufi para Cochabamba, Bolivia. Ha sido completamente reconstruida usando la arquitectura moderna de Trufi Core v5.2.0.

## 📋 Características

- **Mapas Offline**: 4 estilos de mapas offline (OSM Liberty, OSM Bright, Dark Matter, Fiord Color)
- **Mapas Online**: 4 estilos de mapas online desde maps.trufi.app
- **Routing Offline**: Planificación de rutas offline usando GTFS
- **Routing Online**: Planificación de rutas online usando OTP 2.8.1 y OTP 1.5.0
- **POI Layers**: 12 categorías de puntos de interés (educación, salud, transporte, etc.)
- **Navegación**: Navegación paso a paso para transporte público
- **Lugares Guardados**: Guarda tus lugares favoritos
- **Lista de Transporte**: Explora todas las rutas de transporte
- **Tarifas**: Información sobre tarifas de transporte
- **Feedback**: Envía comentarios y sugerencias

## 🏗️ Arquitectura

La app usa la arquitectura modular de Trufi Core v5.2.0 con los siguientes paquetes:

- `trufi_core_maps` - Gestión de mapas (offline y online)
- `trufi_core_routing` - Planificación de rutas (GTFS y OTP)
- `trufi_core_poi_layers` - Capas de puntos de interés
- `trufi_core_navigation` - Navegación paso a paso
- `trufi_core_home_screen` - Pantalla principal
- `trufi_core_saved_places` - Lugares guardados
- `trufi_core_transport_list` - Lista de transporte
- `trufi_core_fares` - Información de tarifas
- `trufi_core_feedback` - Sistema de feedback
- `trufi_core_about` - Información de la app
- `trufi_core_settings` - Configuración

## 📱 Identificadores de la App

- **Android**: `app.trufi.navigator`
- **iOS**: `app.trufi.navigator`
- **Nombre**: Trufi Cochabamba
- **Deep Link Scheme**: `trufiapp://`

## 📂 Estructura de Assets

```
assets/
├── routing/
│   └── cochabamba.gtfs.zip          # Datos GTFS para routing offline
├── search/
│   └── search.json                  # Índice offline de calles y esquinas (tools/search-bolivia-cochabamba)
├── offline/
│   ├── cochabamba.mbtiles           # Tiles de mapa offline
│   ├── styles/                      # Estilos de mapas
│   │   ├── osm-bright/
│   │   ├── osm-liberty/
│   │   ├── dark-matter/
│   │   └── fiord-color/
│   └── fonts/                       # Fuentes para mapas
│       ├── OpenSansRegular/
│       ├── OpenSansBold/
│       ├── OpenSansItalic/
│       ├── RobotoRegular/
│       ├── RobotoMedium/
│       └── RobotoCondensedItalic/
└── pois/                            # Capas de POI del mapa (tools/pois-bolivia-cochabamba)
    ├── education.geojson
    ├── emergency.geojson
    ├── finance.geojson
    ├── food.geojson
    ├── government.geojson
    ├── healthcare.geojson
    ├── recreation.geojson
    ├── religion.geojson
    ├── services.geojson
    ├── shopping.geojson
    ├── toilets.geojson
    ├── tourism.geojson
    ├── transport.geojson
    └── metadata.json                # Categorías, nombres es/en/de, iconos y colores
```

## 🔧 Configuración

### Endpoints de Servicios (de input/domains.txt)

- **Photon (Geocoding)**: https://photon.trufi.app
- **OTP 2.8.1**: https://otp281.trufi.app
- **OTP 1.5.0**: https://otp150.trufi.app
- **MapLibre Styles**: https://maps.trufi.app/styles/

### Coordenadas del Centro

- Latitud: -17.3988354
- Longitud: -66.1626903

### Redes Sociales

- Facebook: https://www.facebook.com/trufiapp/
- Instagram: https://www.instagram.com/trufi.app
- WhatsApp: https://wa.me/59167835296

## 🚀 Desarrollo

### Requisitos

- Flutter SDK **3.47.8**, la versión fijada en `.github/workflows/flutter.yml` (`FLUTTER_VERSION`); con fvm: `fvm install 3.47.8`
- Android SDK (para Android)
- Xcode (para iOS)

### Instalación

1. Clona el repositorio
2. Instala las dependencias:
   ```bash
   flutter pub get
   ```

3. Ejecuta la app:
   ```bash
   # Android
   flutter run --debug

   # iOS
   flutter run --debug

   # Web (sin mapas/routing offline)
   flutter run -d chrome
   ```

### TrufiBol en Android e iOS

La integración requiere Flutter **3.47.8**. Los paquetes de Core se resuelven
desde el fork público `Fercho63036/trufi-core`, fijados al commit
`c50ca5767373b81947f3c06fafc56374c7511895`. Ejecuta `flutter pub get`; no se necesita un checkout local de Core.
`pubspec.lock` se versiona para reproducir la resolución.

El archivo privado `.env` queda excluido de Git. Si falta, copia `.env.example` a
`.env` y aplica `chmod 600 .env`. Introduce personalmente tu clave de consulta en
`TRUFIBOL_API_KEY` dentro de `.env` y cambia `TRUFIBOL_ENABLED=true` cuando quieras
probar TrufiBol. Activa también `TRUFIBOL_GPS_ENABLED=true` para seguir un
vehículo. En iOS se requieren ambos flags. No pegues la clave en comandos,
conversaciones o informes.
Mantén `TRUFIBOL_NOTICES_ENABLED=false` y `TRUFIBOL_MUNICIPIO` vacío hasta confirmar
el municipio con el proveedor.
Los avisos V2 se consultan por coordenadas; la configuración de esta App exige
además un municipio confirmado para habilitarlos. Core incluye avisos interurbanos.

Para una prueba controlada, configura en el `.env` privado
`TRUFIBOL_NOTICES_ENABLED=true` y `TRUFIBOL_MUNICIPIO` con el identificador
confirmado por el proveedor. El interruptor general y los requisitos de plataforma
siguen siendo necesarios. Al terminar, vuelve a desactivar avisos.

```bash
flutter pub get
./scripts/run_trufibol_android.sh <ID_ANDROID>
```

El script selecciona automáticamente un único Android autorizado y usa el
Flutter de `PATH` o `FLUTTER_BIN`. Con varios dispositivos, indica el ID exacto
de `adb devices`. Carga `.env` mediante `--dart-define-from-file`. Para una
prueba privada en iOS con firma configurada, usa un ID de iPhone explícito con
`flutter run -d <ID_IOS> --dart-define-from-file=.env`.

Compila Web sin `.env` ni claves de TrufiBol. El seguimiento directo sigue
deshabilitado en el navegador. Antes de distribuir compilaciones móviles con
seguimiento, se requiere un mecanismo que proteja la credencial de consulta,
pues un valor de `dart-define` puede extraerse del binario.

Las próximas llegadas se abren desde el itinerario seleccionado, después de
planificar origen y destino. El resolvedor de Cochabamba comparte los datos del
planificador local y valida la identidad GTFS antes de consultar el OSM y el punto
de abordaje del primer tramo de transporte. La misma instancia resuelve identidad
y recorrido; no se carga otro GTFS. Los índices antiguos se regeneran
automáticamente al formato 3.

Al cancelar la espera se conserva el itinerario; el botón Ir mantiene su función.
No hay acceso independiente de llegadas cercanas. Los itinerarios peatonales y los
resultados remotos/OTP sin identidad suficiente conservan su presentación normal.
Los avisos y el buzón están disponibles sin seleccionar un itinerario; los avisos
siguen sujetos a su configuración explícita. La espera estimada no se
suma a la duración del viaje. Tras pulsar la opción de esperar un vehículo, el
GPS actualiza su marcador en el mapa existente cuando hay una posición vigente
para la placa y el sentido seleccionados.

La app abre directamente HomeScreen. TrufiBol se inicializa automáticamente cuando
está habilitado y la clave es válida, sin pantalla de aceptación ni registro de
consentimiento. No consulta llegadas al iniciar ni al restaurar un viaje guardado:
las consultas comienzan al planificar un viaje nuevo (incluida la selección
automática del primer itinerario) o al seleccionar un itinerario compatible,
incluso si vuelves a elegir el restaurado. La política de privacidad explica el
envío del punto de abordaje y la identidad de ruta a TrufiBol. Los permisos nativos
de ubicación se mantienen separados y no representan aceptación de TrufiBol.
La configuración persiste en el archivo.
Sin clave o con la función apagada continúa el planificador habitual. Tras editar
`.env`, termina la ejecución y vuelve a lanzar el script; hot reload no recarga los
defines. Los avisos requieren además municipio confirmado y activación explícita.

Los defines se incorporan a la APK y una clave incluida puede extraerse. Usa este
flujo únicamente en dispositivos controlados y no distribuyas compilaciones
Android o iOS con una clave real. Evita salida verbose, trazas de shell y compartir artefactos o logs privados.

### Integración continua

`.github/workflows/flutter.yml` corre en cada pull request y en cada push a `main`: `flutter pub get`, la comprobación de que `lib/l10n` está sincronizado con los ARB (`flutter gen-l10n` + `git diff --exit-code`), `flutter analyze --no-fatal-infos` y `flutter test`. Flutter se fija a la versión de `FLUTTER_VERSION` en ese archivo (hoy 3.47.8), nunca a un canal: es el único sitio donde vive la versión. Las herramientas Node de `tools/` no corren en el CI.

Para subir la versión de Flutter:

1. Instala la nueva versión localmente (`fvm install <versión>`) y repite los cuatro pasos con ella: `~/fvm/versions/<versión>/bin/flutter pub get`, `flutter gen-l10n` (sin cambios en `lib/l10n`), `flutter analyze --no-fatal-infos` y `flutter test`.
2. Si `pub get` cambió `pubspec.lock`, commitea el lock: la caché de pub del CI se renueva con él.
3. Cambia `FLUTTER_VERSION` en `.github/workflows/flutter.yml` y los dos «3.47.8» de este README (requisitos y esta sección), y comprueba que el check del PR queda en verde.

## 📝 Cambios desde trufi-app (v4.0.1)

### ✅ Actualizado

1. **Arquitectura**: De monolítica a modular con paquetes independientes
2. **Trufi Core**: De v4.0.0 a v5.2.0
3. **Mapas Offline**: Nuevo soporte con MapLibre y MBTiles
4. **Routing Offline**: Nuevo soporte con GTFS local
5. **POI Layers**: Sistema dinámico con GeoJSON
6. **API**: Completamente nueva y más simple

### 🔄 Mantenido

1. **Bundle IDs**: `app.trufi.navigator` (Android e iOS)
2. **App Icons**: Iconos originales de trufi-app
3. **Ciudad**: Cochabamba, Bolivia
4. **Datos GTFS**: cochabamba.gtfs.zip

### ❌ Removido

- Código legacy de trufi-app (incompatible con v5.2.0)
- Dependencias antiguas
- Configuraciones obsoletas

## 🔍 Comparación de Versiones

| Aspecto | trufi-app (v4.0.1) | cochabamba-app (v5.0.0) |
|---------|-------------------|------------------------|
| Trufi Core | v4.0.0 | v5.2.0 |
| Arquitectura | Monolítica | Modular |
| Mapas Offline | ❌ | ✅ (4 estilos) |
| Routing Offline | ❌ | ✅ (GTFS) |
| POI Layers | Estático | Dinámico (12 categorías) |
| Flutter SDK | >=2.18.2 <3.0.0 | ^3.10.0 |

## 📦 Dependencias Principales

```yaml
flutter_bloc: ^9.1.1
provider: ^6.1.5+1
go_router: ^17.0.1
latlong2: ^0.9.1
maplibre: ^0.3.3+2
maplibre_gl: ^0.25.0
```

## 📞 Contacto

- Email: feedback@trufi.app
- Feedback Form: https://forms.gle/QMLhJT7N44Bh9zBN6
- Website: https://www.trufi.app/

## 📄 Licencia

Copyright © Trufi Association
