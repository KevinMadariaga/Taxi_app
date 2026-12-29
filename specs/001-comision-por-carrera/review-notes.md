# 001 / 002 — Notas para la revisión de App Store y Google Play
Estado: borrador, 2026-12-22. Pendiente de revisión del abogado antes de enviar.

Fuentes: `specs/001-comision-por-carrera/spec.md` y `plan.md` (D-7: grupo de prueba
`config/comision.pruebas`), `specs/002-validacion-identidad-conductor/spec.md`. Los textos en
español entre comillas son los de la app.

**Ojo con el inicio de sesión:** la pantalla de inicio solo ofrece "Continuar con Google" y, en
iPhone, "Continuar con Apple". No hay entrada con correo y contraseña. Por eso la cuenta de prueba
del conductor debe ser **una cuenta de Google** (correo y contraseña de Google), sin verificación en
dos pasos ni avisos de "dispositivo nuevo", o el revisor no podrá entrar.

---

## 1. Apple — App Review Information → Notes (inglés, para pegar)

```text
Ride is an on-demand transportation app (car and motorcycle) operating in Ocaña, Colombia. A rider requests a real trip and a driver performs it on the street.

PAYMENTS AND WHY IN-APP PURCHASE IS NOT USED
- Riders pay nothing in the app. They pay the driver directly, in cash or by bank transfer, at the end of the trip.
- Ride charges drivers a 5% commission on each completed trip (a driver's first trip has no commission). Drivers prepay a "Balance for ride commissions" ("Saldo para comisiones de carreras") with Wompi, a Colombian payment gateway, in the external browser (Safari). No card form is shown inside the app.
- The balance is in Colombian pesos and is used only to pay that commission. It does not buy digital content, does not unlock app features, cannot be withdrawn and cannot be transferred. A driver needs at least COP 2,000 (or the trip's commission, if higher) to accept a trip.
- We respectfully understand this falls under guideline 3.1.3(e) "Goods and Services Outside of the App", as the commission is a fee on a physical transportation service consumed outside the app. We are glad to adjust if the review team sees it differently.
- Rollout: in this version the commission is NOT yet active for all drivers. Ride will switch it on later from its admin panel, without a new app version. Until then, regular drivers see no balance, no top-up and pay no commission. The driver test account below is in our internal test group, so the reviewer sees the commission, "Mis comisiones" and the top-up already active, exactly as every driver will once it is switched on.

DRIVER IDENTITY VERIFICATION
To accept trip requests, a driver must first verify their identity (once commissions are switched on, this will also be required to receive requests). The driver takes 3 photos of their face with the camera (no photo library). A human administrator compares them with the driver's profile photo. The app asks for explicit consent first, and the photos are deleted once the review is decided. There is no automated biometric matching or facial recognition: on-device ML Kit only checks that one face is visible in the photo.
Camera purpose string: "Usamos la cámara para tu foto de perfil y para validar tu identidad como conductor." (We use the camera for your profile photo and to verify your identity as a driver.)

TEST ACCOUNTS
- Driver (already verified, in our test group, Wompi sandbox): tap "Continuar con Google" (Continue with Google) and sign in with [DRIVER_TEST_EMAIL] / [PASSWORD]
- Rider: [CLIENT_TEST_ACCOUNT]

HOW TO TEST THE TOP-UP
1. Sign in with the driver account.
2. Open the "Cuenta" (Account) tab, then "Mis comisiones" (My commissions).
3. Pick a top-up from the list (COP 2,000 to 20,000). It shows balance + transaction fee = amount to pay, and that the balance only pays commissions and cannot be withdrawn.
4. Tap "Pagar" (Pay). Wompi's checkout opens in Safari (sandbox, no real money).
5. Pay with the Wompi test card [WOMPI_TEST_CARD].
6. Return to Ride. The balance updates once our server confirms the payment with Wompi, usually within a minute.

A full trip needs two devices: the rider account requests it and the driver account accepts it. If that is hard to arrange, contact us at [CONTACT_EMAIL] / [PHONE] and we will join a live test.

KEY SCREENS (the app is in Spanish)
"Mis comisiones" = My commissions
"Saldo para comisiones de carreras" = Balance for ride commissions
"Validar identidad" = Verify identity
"Abona a tus comisiones para aceptar nuevas solicitudes" = Pay into your commissions to accept new requests
"Cuenta" = Account
```

---

## 2. Google Play (inglés)

### 2.1 Declaración de pagos o nota de revisión (si piden explicación)

```text
Ride is an on-demand transportation app (car and motorcycle) in Ocaña, Colombia. Trips are physical services performed on the street.

Riders do not pay in the app: they pay the driver directly, in cash or by bank transfer.

Ride charges drivers a 5% commission per completed trip (the first trip has no commission). Drivers prepay a "Balance for ride commissions" through Wompi, a Colombian payment gateway, opened in the external browser. The balance is in Colombian pesos and is used only to pay that commission on physical transportation services. It does not buy digital goods or content, does not unlock app features, cannot be withdrawn and cannot be transferred.

Because the payment is for a physical service, we understand it is outside the Google Play Billing requirement under the Payments policy, which excludes payments for physical goods and services.

In this version the commission is not yet active for all drivers; Ride will switch it on later from its admin panel. The test driver account is in our internal test group, so the reviewer sees the commission, the balance and the top-up already active.

Test driver account (Continue with Google): [DRIVER_TEST_EMAIL] / [PASSWORD]. Top-up: Account > "Mis comisiones" (My commissions) > pick an amount > "Pagar" (Pay) > Wompi sandbox in the browser > test card [WOMPI_TEST_CARD] > return to the app. Contact: [CONTACT_EMAIL] / [PHONE].
```

### 2.2 Notas para "Data safety" (solo lo que cambia con 001 y 002)

```text
Photos (Photos and videos > Photos)
- Collected: yes (drivers only). Shared with third parties: no.
- What: 3 face photos taken with the camera to verify a driver's identity, plus a copy of the profile photo used for the comparison.
- Purpose: Fraud prevention, security, and compliance; Account management.
- Processing: reviewed by a human administrator. No automated biometric matching. Deleted once the review is decided, or when the driver deletes the account or withdraws consent.
- Required for drivers to accept trips (and, once commissions are switched on, to receive them); not collected from riders.

Financial info
- Card or bank details: not collected by the app. Payments are entered on Wompi's checkout in the external browser; the app never sees them.
- Purchase history: collected (top-up amount, status, Wompi reference and transaction id, commissions charged). Not shared. Purpose: App functionality; Fraud prevention, security, and compliance.
```

---

## 3. Versión en español (para entenderlas)

### 3.1 Nota para Apple

Ride es una app de transporte bajo demanda (carro y moto) en Ocaña, Colombia. El cliente pide un
viaje real y el conductor lo hace en la calle.

**Pagos y por qué no se usa la compra integrada de Apple**
- El cliente no paga nada en la app: le paga al conductor directamente, en efectivo o por
  transferencia, al terminar el viaje.
- Ride le cobra al conductor una comisión del 5 % por cada carrera completada (la primera carrera
  no paga comisión). El conductor prepaga un "Saldo para comisiones de carreras" con Wompi, una
  pasarela de pagos colombiana, en el navegador externo (Safari). La app no muestra ningún
  formulario de tarjeta.
- El saldo es en pesos y solo paga esa comisión. No compra contenido digital, no desbloquea
  funciones, no se retira y no se transfiere. Para aceptar una carrera se necesitan al menos $2.000
  (o la comisión de esa carrera, si es mayor).
- Con respeto, entendemos que esto entra en la regla 3.1.3(e) "Bienes y servicios fuera de la app",
  porque la comisión es sobre un servicio de transporte físico que se consume fuera de la app. Con
  gusto ajustamos si el equipo de revisión lo ve distinto.
- Salida por etapas: en esta versión la comisión **todavía no está activa para todos** los
  conductores. Ride la activará después desde su panel de administración, sin otra versión de la
  app. Hasta entonces, un conductor normal no ve saldo ni recargas y no paga comisión. La cuenta de
  prueba del conductor está en el grupo de prueba interno (`config/comision.pruebas`), por eso el
  revisor ve la comisión, "Mis comisiones" y el abono ya activos, igual que los verá cada conductor
  cuando se active.

**Validación de identidad del conductor**
Para aceptar solicitudes, el conductor primero valida su identidad (cuando se active la comisión,
también hará falta para recibirlas). Se toma 3 fotos de la cara con la cámara (sin galería).
Un administrador las compara a ojo con la foto de perfil. La app pide antes un consentimiento
expreso y las fotos se borran cuando se decide la revisión. No hay comparación biométrica automática
ni reconocimiento facial: ML Kit, en el teléfono, solo comprueba que se vea una cara. Texto del
permiso de cámara: "Usamos la cámara para tu foto de perfil y para validar tu identidad como
conductor."

**Cuentas de prueba**
- Conductor (ya validado, en el grupo de prueba, Wompi en pruebas): "Continuar con Google" con
  [DRIVER_TEST_EMAIL] / [PASSWORD].
- Cliente: [CLIENT_TEST_ACCOUNT].

**Cómo probar el abono**
1. Entrar con la cuenta del conductor.
2. Pestaña "Cuenta" → "Mis comisiones".
3. Elegir un abono de la lista ($2.000 a $20.000). Muestra saldo + costo de transacción = total,
   y que el saldo solo paga comisiones y no se retira.
4. Tocar "Pagar": Wompi se abre en Safari (pruebas, sin dinero real).
5. Pagar con la tarjeta de prueba de Wompi [WOMPI_TEST_CARD].
6. Volver a Ride: el saldo se actualiza cuando el servidor confirma el pago con Wompi, normalmente
   en menos de un minuto.

Un viaje completo necesita dos teléfonos: la cuenta cliente lo pide y la del conductor lo acepta.
Si es difícil, escríbannos a [CONTACT_EMAIL] / [PHONE] y hacemos una prueba en vivo.

**Pantallas clave:** "Mis comisiones" = My commissions · "Saldo para comisiones de carreras" = Balance for
ride commissions · "Validar identidad" = Verify identity · "Abona a tus comisiones para aceptar nuevas
solicitudes" = Pay into your commissions to accept new requests · "Cuenta" = Account.

### 3.2 Nota para Google Play

Ride es una app de transporte bajo demanda en Ocaña; los viajes son servicios físicos. El cliente
no paga en la app: le paga al conductor en efectivo o por transferencia. Ride le cobra al conductor
el 5 % por carrera completada (la primera no paga) y el conductor prepaga un saldo con Wompi en el
navegador externo. Ese saldo, en pesos, solo paga la comisión de servicios de transporte físicos: no
compra bienes ni contenido digital, no desbloquea funciones, no se retira ni se transfiere. Como el
pago es por un servicio físico, entendemos que queda fuera de la exigencia de Google Play Billing de
la política de pagos. En esta versión la comisión todavía no está activa para todos; la cuenta de
prueba la ve activa porque está en el grupo de prueba. Incluye la cuenta de prueba, los pasos de la
recarga y el contacto.

**Data safety (borrador para el abogado)**
- **Fotos:** se recolectan (solo de conductores), no se comparten. Son las 3 fotos de la cara y la
  copia de la foto de perfil. Propósito: prevención de fraude y seguridad; gestión de la cuenta.
  Las revisa una persona, sin biometría automática, y se borran al decidir la revisión, al eliminar
  la cuenta o al retirar el consentimiento. Obligatorias para que el conductor acepte carreras (y,
  desde que se active la comisión, también para recibirlas). No se recolectan de los clientes.
- **Datos de pago:** la app no recolecta tarjeta ni cuenta bancaria: se escriben en Wompi, en el
  navegador. Sí recolecta el historial de compras (monto de la recarga, estado, referencia e
  identificador de Wompi, comisiones), sin compartirlo. Propósito: funcionamiento de la app;
  prevención de fraude y seguridad.

---

## 4. Lista de verificación antes de enviar

- [ ] Rellenar los placeholders: `[DRIVER_TEST_EMAIL]`, `[PASSWORD]`, `[CLIENT_TEST_ACCOUNT]`,
      `[WOMPI_TEST_CARD]`, `[CONTACT_EMAIL]`, `[PHONE]`. No poner llaves ni secretos de Wompi.
- [ ] La cuenta del conductor de prueba es de Google, sin verificación en dos pasos (la app no tiene
      entrada con correo y contraseña).
- [ ] Los uid del conductor y del cliente de prueba están en `config/comision.pruebas` con una fecha
      ya pasada (si no, el conductor está en la fase previa: no ve "Mis comisiones" ni puede recargar,
      RF-70 y RF-54), el conductor tiene la identidad validada (aprobada por un administrador; sin
      eso no puede aceptar, RF-71) y saldo suficiente para aceptar.
- [ ] Las llaves de Wompi cargadas en el servidor son las de pruebas (`pub_test_`, `prv_test_`) y la
      URL de eventos apunta a `wompiEventos`; una recarga de prueba de principio a fin funciona.
- [ ] La tarjeta de prueba es la que publica Wompi para su ambiente de pruebas, con resultado
      aprobado.
- [ ] Ninguna pantalla, aviso ni texto de ayuda dice "puntos", "créditos" ni "monedas" (tampoco
      "membresía", RF-3).
- [ ] Confirmar las reglas vigentes en developer.apple.com/app-store/review/guidelines (número y
      texto de 3.1.3(e); se quitó la cita a 3.1.5(a) porque en las reglas recientes 3.1.5 trata de
      criptomonedas) y en la política de pagos de Google Play (que siga excluyendo servicios
      físicos). Pueden haber cambiado.
- [ ] Política de privacidad actualizada: fotos de identidad, revisión por administradores, plazos
      de borrado, datos de pago procesados por Wompi y datos que se conservan al eliminar la cuenta.
- [ ] Etiquetas de privacidad de App Store ("App Privacy") alineadas con lo de Data safety.
- [ ] El abogado revisó estas notas, el texto de autorización de la 002 y los plazos.
