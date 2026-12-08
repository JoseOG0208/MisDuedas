# Mis Deudas

App nativa para iPhone (SwiftUI + SwiftData, iOS 17+) para llevar el control de las compras con tarjetas de crédito, propias y a nombre de otras personas. Todo se guarda localmente en el iPhone: sin iCloud, sin servidores.

## Funcionalidades
- Tarjetas con día de corte y de pago (COP, formato colombiano).
- Compras con cuotas (cuota fija = total / cuotas) y categoría de mi parte.
- Compra mía, de otra persona o dividida, con montos personalizados y sin intereses.
- Personas con saldo pendiente, historial y estado de cuenta para compartir.
- Dashboard con Swift Charts: me deben, mío vs. otros por mes y gastos por categoría.
- Notificaciones locales: pago de cada tarjeta y recordatorio de cobro por persona.
- Face ID al abrir y botón para ocultar montos.
- Modo claro, oscuro o automático.
- Respaldo JSON (exportar/importar) en la app Archivos.
- **Importación de SMS del banco** con la acción de Atajos «Registrar SMS de compra», bandeja «Por clasificar», detección de duplicados y patrones configurables por banco (AV Villas incluido).
- Español e inglés.

## Estructura
```
MisDeudas/
  App/        Punto de entrada, pestañas, bloqueo
  Models/     Modelos SwiftData y lógica de negocio
  Services/   Formato COP, parser de SMS, importador, notificaciones, respaldo, Face ID
  Intents/    App Intent para Atajos
  Views/      Inicio, Compras, Bandeja, Personas, Tarjetas, Ajustes
  Resources/  Assets y catálogos de idioma (.xcstrings)
MisDeudasTests/  Pruebas del parser (con SMS reales), importador y divisiones
scripts/build-ipa.sh  Genera un .ipa sin firmar para SideStore
```

## Desarrollo
- Abrir `MisDeudas.xcodeproj` en Xcode 16 o superior.
- Pruebas: `Cmd + U`.
- En el simulador (solo DEBUG), los argumentos de lanzamiento `-demoData` cargan datos de ejemplo y `-tab purchases|people|cards|settings|inbox` abre una pestaña.

---

## Instalar en el iPhone con Xcode y cuenta gratuita

1. **Agrega tu Apple ID a Xcode:** Xcode › Settings › Accounts › `+` › Apple ID. Se crea un equipo «(Personal Team)».
2. **Abre el proyecto:** abre `MisDeudas.xcodeproj` y selecciona el target **MisDeudas** › pestaña **Signing & Capabilities**.
   - Marca **Automatically manage signing**.
   - En **Team**, elige *Tu nombre (Personal Team)*.
   - El **Bundle Identifier** es `com.joseog0208.misdeudas`. Si Xcode dice que no está disponible, cámbialo (por ejemplo, `com.joseog0208.misdeudas2`) y no lo vuelvas a cambiar.
3. **Conecta el iPhone por cable:** desbloquéalo y toca **Confiar** en este computador.
4. **Activa el Modo de desarrollador:** en el iPhone, ve a Configuración › Privacidad y seguridad › **Modo de desarrollador** › activar. El iPhone se reinicia; al volver, confirma **Activar**.
5. **Instala la app:** en Xcode, elige tu iPhone como destino (arriba, junto al esquema) y pulsa **▶ Run** (`Cmd + R`).
6. **Confía en el desarrollador:** la primera vez, iOS dice «Desarrollador no confiable». En el iPhone, ve a Configuración › General › **VPN y gestión de dispositivos**, toca tu Apple ID › **Confiar**.
7. **Abre Mis Deudas y acepta los permisos:** notificaciones al crear la primera tarjeta, y Face ID al activarlo en Ajustes.

**Límites de la cuenta gratuita:** la firma dura **7 días**, puedes tener máximo 3 apps instaladas así y se pueden crear 10 App IDs por semana.

## Renovar cada 7 días sin perder datos

Al vencer la firma, la app no abre, pero **los datos siguen en el iPhone**. Para renovar:

1. Conecta el iPhone, abre el proyecto en Xcode y pulsa **▶ Run** otra vez, con el mismo Apple ID, el mismo Team y el mismo Bundle ID.
2. Xcode instala encima de la app existente: es una **actualización** y la base de datos se conserva.

**Reglas para no perder nada:**
- **Nunca borres la app** del iPhone: borrarla borra sus datos.
- **No cambies el Bundle ID:** cambiarlo crea otra app distinta y vacía.
- Haz **respaldos periódicos** desde Ajustes › Exportar respaldo (JSON), y guárdalos en la app Archivos (En mi iPhone o iCloud Drive).
- **Opcional:** en Xcode › Window › Devices and Simulators, marca **Connect via network** para renovar por Wi-Fi sin cable, siempre que el Mac y el iPhone estén en la misma red.
- **Recordatorio:** crea en el Calendario un evento repetido cada 6 días que diga «Renovar Mis Deudas».

## Alternativa: SideStore (renovar desde el iPhone, sin Mac)

SideStore firma las apps con tu Apple ID gratuito y las renueva **desde el mismo iPhone** usando una VPN local (LocalDevVPN). Así no necesitas el Mac cada semana, solo la primera vez.

1. **Instala SideStore:** sigue la guía oficial en https://sidestore.io (sección *Installation*). La primera vez necesitas un computador para:
   - Instalar SideStore con el instalador que recomiendan (iloader, o AltServer/Sideloadly según la guía vigente).
   - Generar el **pairing file** del iPhone e importarlo en SideStore.
   - Instalar la app **LocalDevVPN** desde el App Store.
2. **Genera el `.ipa` de Mis Deudas** en el Mac:
   ```sh
   ./scripts/build-ipa.sh      # crea build/MisDeudas.ipa
   ```
   Pásalo al iPhone por AirDrop o guárdalo en Archivos.
3. **Instala el `.ipa`:** activa LocalDevVPN, abre SideStore › **My Apps** › **+** y elige `MisDeudas.ipa`. SideStore lo firma con tu Apple ID.
4. **Renueva:** antes de 7 días, con LocalDevVPN activa, abre SideStore › **My Apps** › **Refresh All**. Opcionalmente, crea una automatización de Atajos diaria con la acción de SideStore «Refresh All».

**Importante sobre los datos al pasar de Xcode a SideStore:** SideStore suele agregar un sufijo al Bundle ID, así que la app que instala es **otra app**, con una base de datos vacía. Para llevarte tus datos:
1. En la versión instalada con Xcode, ve a Ajustes › **Exportar respaldo** y guárdalo en Archivos.
2. Instala con SideStore y, en la nueva app, ve a Ajustes › **Importar respaldo**.
3. Borra la versión de Xcode solo después de comprobar que todo quedó bien.

El límite de 3 apps aplica también aquí, y SideStore cuenta como una.

## Automatización de Atajos para los SMS del banco

1. Abre la app **Atajos** › pestaña **Automatización** › **+** (o **Nueva automatización**).
2. Elige **Mensaje**.
3. Configura el disparador:
   - **El mensaje contiene:** `COMPRA`.
   - **Remitente:** el contacto o número corto de AV Villas. Si no sabes cuál es, revisa el remitente de un SMS de compra en Mensajes y guárdalo como contacto.
4. Marca **Ejecutar inmediatamente** y desactiva **Notificar al ejecutar** si no quieres ese aviso. Toca **Siguiente**.
5. Toca **Nueva automatización en blanco** › **Agregar acción**, busca **Mis Deudas** y elige **Registrar SMS de compra**.
6. Toca el campo **Texto del mensaje** › **Seleccionar variable** › **Entrada del atajo** y, si te lo pregunta, elige **Contenido**.
7. Toca **OK** o **Listo**.

**Para probar** sin esperar una compra real, crea un atajo normal con la misma acción, escribe a mano el texto de un SMS de ejemplo y ejecútalo. Debe aparecer en la bandeja **Por clasificar**, con un contador en Inicio.

**Notas:**
- Si el mismo SMS llega dos veces, la app lo ignora.
- Si llega un SMS que no es una compra, como un código OTP, también se ignora.
- Si la firma de la app vence, la automatización falla. Los SMS siguen en Mensajes: cópialos y usa **Pegar SMS** en la bandeja.
- Para agregar otro banco, ve a Ajustes › Bancos y patrones de SMS › Agregar banco. Pega un SMS de ejemplo y ajusta los patrones hasta que el probador extraiga bien los datos.
