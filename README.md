# ScamLens — Entrega final del Sprint 3

ScamLens es una aplicación móvil y web de ciberseguridad preventiva desarrollada en **Flutter + Supabase**. Su objetivo es ayudar al usuario a decidir si debe abrir un enlace antes de exponerse a phishing, smishing o suplantación de marcas. Analiza enlaces en mensajes SMS pegados por el usuario y en códigos QR escaneados, explica las señales de riesgo y bloquea la apertura desde la aplicación cuando encuentra una amenaza confirmada.

---

## 1. Instalación y ejecución

Se requiere Git, Flutter SDK con Dart compatible con `^3.13.5`, Chrome o un entorno Android configurado y conexión a Internet para los servicios del backend. Ejecuta los comandos de Flutter desde `scamlens/`.

```bash
git clone https://github.com/St4lin-39/ScamLens.git
cd ScamLens
git checkout sprint3
cd scamlens
flutter pub get
```

### Configuración opcional de Google Safe Browsing (US-10)

ScamLens combina su catálogo propio en Supabase (`public.indicator_of_compromise`) con consultas en tiempo real a **Google Safe Browsing API**. Para habilitar la fuente externa sin exponer credenciales en Git, crea un archivo `scamlens/env.json` (ignorado en `.gitignore`):

```json
{
  "SAFE_BROWSING_API_KEY": "TU_API_KEY_DE_GOOGLE_SAFE_BROWSING"
}
```

Puedes ejecutar la aplicación con el archivo de ejemplo o pasar el valor directamente mediante `--dart-define`. Sustituye el marcador por tu clave en tu entorno local.

```bash
# En Chrome
flutter run -d chrome --dart-define-from-file=env.json

# Alternativa con un valor de ejemplo
flutter run -d chrome --dart-define=SAFE_BROWSING_API_KEY=CLAVE_DE_EJEMPLO

# O en servidor web local (puerto personalizado)
flutter run -d web-server --web-port=8090 --dart-define-from-file=env.json

# O en dispositivo Android conectado por USB
flutter run -d <id-dispositivo> --dart-define-from-file=env.json
```

> Si ejecutas `flutter run -d chrome` sin `env.json`, la aplicación funciona igualmente utilizando el catálogo de IOCs y marcas oficiales almacenados en Supabase.

### Verificación estática y suite de pruebas

```bash
flutter analyze
flutter test
```

Para generar un APK release en una ejecución futura, usa el siguiente comando desde `scamlens/`. El artefacto queda en `build/app/outputs/flutter-apk/app-release.apk`.

```bash
flutter build apk --release --dart-define-from-file=env.json
```

---

## 2. Registro, inicio de sesión y navegación principal (Sprint 1)

1. Al abrir la aplicación, inicia sesión (`Sign in`) con una cuenta existente o selecciona `Don't have an account? Sign up` para registrarte.
2. Completa nombre, apellido, correo electrónico, contraseña (mínimo 6 caracteres) y confirmación. Tras crear la cuenta, serás redirigido al inicio de sesión.
3. **Se requiere sesión autenticada** para utilizar los analizadores, enviar reportes comunitarios y sincronizar tu historial personal bajo políticas *Row Level Security (RLS)*.
4. Desde la barra de navegación inferior (`BottomNavigationBar`) accedes a los 4 módulos del MVP:
   - **`Scanner`**: Lector de códigos QR en tiempo real.
   - **`Messages`**: Analizador anti-smishing de enlaces en mensajes SMS.
   - **`History`**: Historial cronológico de escaneos y auditoría de reglas evaluadas (Sprint 3).
   - **`Community / Profile`**: Resumen del perfil, acceso a **`Community Reports`** (Sprint 3) y cierre de sesión (`Sign out`).

---

## 3. Análisis de enlaces en SMS, códigos QR y Semáforo de Riesgo (Sprint 2)

1. Entra a **`Messages`** para pegar un mensaje con uno o varios enlaces (`Analyze links`), o a **`Scanner`** para enfocar un código QR físico (generable en [QR Code Monkey](https://www.qrcode-monkey.com/es/)).
2. Revisa la URL normalizada, el destino HTTP confirmado (en plataformas nativas cuando hay acortadores), el **semáforo de riesgo (`Green`, `Yellow`, `Red`)**, el detalle de evidencias (`Evaluation details`) y el progreso real de cada etapa (`Analysis stages`).
3. La evaluación combina señales como el esquema HTTP, las direcciones IP y los dominios sospechosos con el catálogo de marcas oficiales. La comparación por distancia de Levenshtein ayuda a identificar dominios que imitan a una marca mediante cambios pequeños en el nombre.

### Dominios oficiales del catálogo de Supabase (`public.official_brand`)

| Marca | Dominio oficial |
|---|---|
| Mercado Libre Colombia | `mercadolibre.com.co` |
| DIAN | `dian.gov.co` |
| Microsoft | `microsoft.com` |
| Nequi | `nequi.com.co` |
| Servientrega | `servientrega.com` |
| Banco de Bogotá | `bancodebogota.com` |
| Davivienda | `davivienda.com` |
| Bancolombia | `bancolombia.com` |
| Inter Rapidísimo | `interrapidisimo.com` |
| BBVA Colombia | `bbva.com.co` |
| Google | `google.com` |
| DaviPlata | `daviplata.com` |

### Ejemplos para probar el semáforo y la detección heurística

**Verde — Dominio oficial reconocido (`Green · Recognized official domain`)**
```text
Review official services at https://www.microsoft.com or https://sucursalpersonas.bancolombia.com/login
```

**Amarillo — Dominio desconocido o señales de precaución (`Yellow · Caution`)**
```text
Check this order status at http://ejemplo-desconocido-2026.com/order?id=44
```

**Rojo — Posible suplantación de marca por Levenshtein (`Red · Possible impersonation`)**
```text
Urgent verification required at https://goog1e.com or https://seguridad.bancol0mbia.com/clave
```

---

## 4. Novedades del Sprint 3 (Cierre del MVP)

### 4.1 Buzón Comunitario de Reporte de Amenazas (US-09)

Permite a cualquier usuario autenticado reportar enlaces sospechosos para alimentar colaborativamente la inteligencia de amenazas:

- **Desde un análisis QR o SMS:** Cada enlace evaluado incluye el botón **`Report Threat`**, que abre el formulario prellenando la URL detectada y el texto original del SMS.
- **Desde el perfil:** En **`Community / Profile`** → **`Community Reports`** puedes consultar el estado de tus reportes enviados (`PENDING`, `APPROVED`, `REJECTED`) o crear un reporte nuevo manualmente.
- **Evidencia opcional.** El formulario admite una captura JPEG o PNG de hasta 5 MiB en el bucket privado `threat-report-evidence` de Supabase Storage. Los reportes se guardan en `public.threat_report` bajo RLS.
- **Validación administrativa.** En el editor de tablas de Supabase Dashboard, un administrador revisa la URL, el mensaje y la evidencia disponible. Los reportes empiezan en `PENDING` y el administrador cambia su estado a `APPROVED` o `REJECTED`. Al aprobar un reporte, un *trigger* registra automáticamente su URL como IOC activo de fuente `COMMUNITY_VERIFIED` o conserva el indicador activo existente. Si la publicación falla, PostgreSQL revierte la aprobación.

### 4.2 Verificación y Bloqueo por Indicadores de Compromiso — IOCs (US-10)

Contrasta cada enlace procesado (tanto la URL de entrada como el destino expandido) descomponiendo y canonizando candidatos de tipo **`URL`**, **`DOMAIN`** (jerarquía de subdominios hasta el dominio raíz, excluyendo *hostings* compartidos y marcas oficiales para evitar falsos positivos) e **`IP`**:

1. **Catálogo de Supabase (`public.indicator_of_compromise`).** Busca coincidencias activas entre los indicadores registrados, entre ellos los de fuente `OPENPHISH`, `URLHAUS` y `COMMUNITY_VERIFIED`. Si hay coincidencia, termina la búsqueda.
2. **Fuente secundaria en tiempo real (`Google Safe Browsing API`):** Si el enlace no figura aún en la tabla propia y `SAFE_BROWSING_API_KEY` está configurada, consulta `threatMatches:find` (`SOCIAL_ENGINEERING`, `MALWARE`, `UNWANTED_SOFTWARE`).
3. **Escalamiento y bloqueo.** Una coincidencia confirmada muestra el banner **`CONFIRMED THREAT BLOCKED (IOC)`**, indica el tipo de amenaza y la fuente que devolvió la coincidencia, fuerza el **Semáforo Rojo (`Red · Confirmed malicious threat`)** e inhabilita la apertura directa desde el análisis. Las coincidencias atribuidas a Google Safe Browsing corresponden a respuestas de su API.

**Mensajes seguros de prueba para US-10:**

```text
Test Supabase DOMAIN & IP IOCs: https://login.secure-verify-account.xyz/auth and http://198.51.100.42:8080/app.apk
```

```text
Test Google Safe Browsing official test page: https://testsafebrowsing.appspot.com/s/phishing.html
```

### 4.3 Historial de Escaneos y Auditoría de Riesgo (US-11)

- **Persistencia transaccional automática:** Al finalizar cada análisis de URL en **`Scanner`** (`QR`) o **`Messages`** (`SMS`), ScamLens registra de forma asíncrona no bloqueante el escaneo en `public.scanning`, su veredicto y tiempo en milisegundos en `public.risk_test`, y cada regla evaluada en `public.heuristic_detail` mediante la función RPC `record_scan_with_details`.
- **Orden cronológico LIFO (`History`):** Accesible desde la pestaña **`History`** de la barra inferior, mostrando primero los análisis más recientes con etiqueta de origen (`QR` o `SMS`), fecha/hora, URL evaluada y pastilla del semáforo (`GREEN`, `YELLOW`, `RED`).
- **Filtros rápidos y limpieza:** Soporta filtrado instantáneo en memoria (`All`, `Only Dangerous`, `Caution`, `Only Safe`) y borrado completo del historial del usuario (`Clear history` con diálogo de confirmación y `ON DELETE CASCADE` en base de datos).
- **Desglose de reglas (`Scan Details`):** Al tocar cualquier registro del historial se abre la vista de auditoría con el puntaje de riesgo (`Score/100`), el tiempo de procesamiento (`ms`), los metadatos del enlace y la lista detallada de reglas evaluadas (`Evaluated Rules`).

---

## 5. Resumen del MVP por Sprints y alcance técnico

| Sprint | Historias | Capacidades entregadas |
|---|---|---|
| **Sprint 1** | US-01 a US-03 | Registro, inicio de sesión persistente, resumen de perfil y cierre de sesión con Supabase Auth + RLS. |
| **Sprint 2** | US-04 a US-08 | Escáner QR nativo, analizador de enlaces en SMS, normalización y expansión segura anti-SSRF de URLs, detección de suplantación por Levenshtein (`official_brand`) y Patrón Semáforo. |
| **Sprint 3** | US-09 a US-11 | Buzón comunitario de amenazas con evidencia en Storage (`threat_report`), bloqueo híbrido por IOCs (`indicator_of_compromise` + Google Safe Browsing) e historial cronológico auditable (`scanning` + `risk_test` + `heuristic_detail`). |

## 6. Arquitectura, tecnologías y modelo de datos

La aplicación sigue **Clean Architecture**. El dominio contiene entidades, casos de uso y contratos de repositorios. La capa de datos implementa los repositorios y el acceso a Supabase y a servicios HTTP. La interfaz Flutter usa **BLoC** (`bloc` y `flutter_bloc`) para procesar eventos y representar estados de autenticación, análisis, reportes e historial.

```text
ScamLens/
├── README.md
└── scamlens/
    ├── android/                   # Configuración del APK
    ├── assets/                    # Recursos de la aplicación
    ├── lib/
    │   ├── main.dart               # Inicio y composición de dependencias
    │   ├── features/               # Auth, login, register, home, scanner,
    │   │                           # smishing, threat_report e history
    │   ├── shared/                 # URLs, riesgo, marcas, IOCs y progreso
    │   └── components/, core/, theme/
    ├── supabase/migrations/        # Esquema y políticas del backend
    └── test/                       # Pruebas automatizadas
```

El cliente utiliza Dart, Flutter, `mobile_scanner` para QR, `image_picker` para imágenes, paquetes de permisos, `http` y `supabase_flutter`. **Supabase** proporciona Auth para las cuentas y sesiones, PostgreSQL para los datos y Storage para la evidencia privada. Las políticas **Row Level Security (RLS)** restringen el acceso según la sesión y la propiedad de los datos. Los usuarios autenticados pueden consultar los catálogos activos de marcas e indicadores.

| Entidad | Datos y relaciones |
|---|---|
| `auth.users` y `public.user` | Identidad en Supabase Auth y perfil asociado por ID. |
| `public.official_brand` | Marcas activas y dominios oficiales para evaluar suplantaciones. |
| `public.indicator_of_compromise` | Indicadores de URL, dominio o IP, con tipo de ataque, fuente y estado activo. |
| `public.threat_report` | Reportes por usuario con URL, mensaje opcional, referencia opcional a evidencia privada y estado de revisión. |
| `public.scanning` | Escaneos por usuario con origen QR o SMS y datos del enlace analizado. |
| `public.risk_test` | Resultado, puntaje y duración de la evaluación asociada a un escaneo. |
| `public.heuristic_detail` | Evidencias de reglas evaluadas, asociadas a una evaluación y, cuando corresponde, a una marca. |

## 7. Entrega e instalación para evaluadores

| Dato | Entrega |
|---|---|
| Aplicación | ScamLens |
| Versión y build | `3.0.0+3` |
| Package ID | `icesi.edu.co.scamlens` |
| Rama | `sprint3` |
| APK release | 69.5 MB |
| Pruebas automatizadas | 771 aprobadas en la última ejecución de la entrega |
| Validación funcional | Exitosa en un dispositivo Android físico |
| Distribución | Firebase App Distribution |

1. Abre desde un dispositivo Android la invitación que el equipo proporciona por un canal privado.
2. Inicia sesión con la cuenta de Google que usarás para aceptar la invitación y descarga el APK de ScamLens `3.0.0+3`.
3. Abre el APK. Si Android lo solicita, permite la instalación desde la aplicación que abrió el archivo. Luego abre ScamLens y crea una cuenta o inicia sesión.

Firebase se usa exclusivamente para distribuir el APK. Supabase sigue siendo el backend de ScamLens.

## 8. Consideraciones de alcance y seguridad

- **Firma del APK.** El build release usa la firma de depuración de Android para fines académicos.
- **Clave de Google Safe Browsing.** `--dart-define` y `--dart-define-from-file` incorporan la clave al cliente. Una clave incluida en el APK puede extraerse y no constituye un secreto protegido.
- **Cobertura de la verificación.** Google Safe Browsing depende de la configuración y de la disponibilidad de red. El análisis puede seguir con las fuentes disponibles y las heurísticas locales.

- **Expansión HTTP en navegadores:** Debido a las políticas CORS y restricciones de *sockets* del navegador, la expansión HTTP directa con fijado de IP (`PublicAddressPolicy`) opera en plataformas nativas (Android/iOS/Desktop) y se reporta explícitamente como no disponible cuando se ejecuta en Chrome, manteniendo intactas las verificaciones de Levenshtein, heurísticas locales e IOCs.
- **Naturaleza preventiva:** Un resultado en **Verde** confirma que el dominio pertenece al catálogo oficial y no presenta alertas en los IOCs ni heurísticas locales evaluadas, pero **no garantiza seguridad absoluta** frente a compromisos internos de un sitio legítimo.

---

## Equipo de desarrollo

- **Luis Fernando Soto**
- **José David Libreros**
- **Jhony Bolaños García**

*Asignatura: Aplicaciones Móviles — Universidad Icesi*
