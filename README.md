# ScamLens — Sprint 3 (MVP)

Aplicación móvil y web de ciberseguridad preventiva desarrollada en **Flutter + Supabase** bajo **Clean Architecture** y **`flutter_bloc`** para interceptar enlaces en mensajes SMS y códigos QR, desenmascarar acortadores, detectar suplantación de marcas (Levenshtein), bloquear amenazas confirmadas mediante Indicadores de Compromiso (IOCs), gestionar reportes comunitarios y auditar el historial de evaluaciones.

---

## 1. Instalación y ejecución

**Requisitos:** Git, Flutter SDK, Google Chrome (o dispositivo Android físico) y conexión a Internet.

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

Ejecuta la aplicación inyectando el archivo de variables:

```bash
# En Chrome
flutter run -d chrome --dart-define-from-file=env.json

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
- **Evidencia multimedia y seguridad:** Soporta adjuntar capturas de pantalla almacenadas de forma privada en Supabase Storage (`threat-report-evidence`) y registra el reporte en `public.threat_report` bajo RLS. Cuando un reporte es aprobado (`APPROVED`), un *trigger* en PostgreSQL publica automáticamente el indicador en `public.indicator_of_compromise` con fuente `COMMUNITY_VERIFIED`.

### 4.2 Verificación y Bloqueo por Indicadores de Compromiso — IOCs (US-10)

Contrasta cada enlace procesado (tanto la URL de entrada como el destino expandido) descomponiendo y canonizando candidatos de tipo **`URL`**, **`DOMAIN`** (jerarquía de subdominios hasta el dominio raíz, excluyendo *hostings* compartidos y marcas oficiales para evitar falsos positivos) e **`IP`**:

1. **Fuente primaria rápida (`public.indicator_of_compromise` en Supabase):** Consulta indexada de baja latencia sobre amenazas confirmadas por la comunidad y *feeds* abiertos (`OPENPHISH`, `URLHAUS`, `COMMUNITY_VERIFIED`). Si hay coincidencia, aplica cortocircuito inmediato.
2. **Fuente secundaria en tiempo real (`Google Safe Browsing API`):** Si el enlace no figura aún en la tabla propia y `SAFE_BROWSING_API_KEY` está configurada, consulta `threatMatches:find` (`SOCIAL_ENGINEERING`, `MALWARE`, `UNWANTED_SOFTWARE`).
3. **Escalamiento y bloqueo:** Cualquier coincidencia con un IOC activo muestra el banner **`CONFIRMED THREAT BLOCKED (IOC)`** indicando el tipo de ataque y la fuente, fuerza el **Semáforo Rojo (`Red · Confirmed malicious threat`)** e inhabilita la apertura directa.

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

### Consideraciones de alcance y seguridad

- **Expansión HTTP en navegadores:** Debido a las políticas CORS y restricciones de *sockets* del navegador, la expansión HTTP directa con fijado de IP (`PublicAddressPolicy`) opera en plataformas nativas (Android/iOS/Desktop) y se reporta explícitamente como no disponible cuando se ejecuta en Chrome, manteniendo intactas las verificaciones de Levenshtein, heurísticas locales e IOCs.
- **Naturaleza preventiva:** Un resultado en **Verde** confirma que el dominio pertenece al catálogo oficial y no presenta alertas en los IOCs ni heurísticas locales evaluadas, pero **no garantiza seguridad absoluta** frente a compromisos internos de un sitio legítimo.

---

## Equipo de desarrollo

- **Luis Fernando Soto**
- **José David Libreros**
- **Jhony Bolaños García**

*Asignatura: Aplicaciones Móviles — Universidad Icesi*
