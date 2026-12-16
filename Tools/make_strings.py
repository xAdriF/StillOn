#!/usr/bin/env python3
"""Generates StillOn/Resources/Localizable.xcstrings from the keys extracted by
Xcode, using the Spanish translations below."""

import json
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
KEYS_FILE = "/tmp/keys.txt"
OUT = os.path.join(ROOT, "StillOn/Resources/Localizable.xcstrings")

ES = {
    "%lld": "%lld",
    "%1$lld h %2$lld min": "%1$lld h %2$lld min",
    "%lld m": "%lld m",
    "%lld min": "%lld min",
    "%lld%%": "%lld%%",
    "1 hour": "1 hora",
    "1 hour 30 minutes": "1 hora 30 minutos",
    "1 minute": "1 minuto",
    "1–1440": "1–1440",
    "1–1440 min": "1–1440 min",
    "2 hours": "2 horas",
    "2 minutes": "2 minutos",
    "4 hours": "4 horas",
    "5 minutes": "5 minutos",
    "8 hours": "8 horas",
    "12 hours": "12 horas",
    "15 minutes": "15 minutos",
    "30 minutes": "30 minutos",
    "30 seconds": "30 segundos",
    "45": "45",
    "45 minutes": "45 minutos",
    "A hard ceiling for a single session. StillOn restores normal sleep settings when it is reached.":
        "Un límite máximo por sesión. StillOn restaura el comportamiento normal de reposo al alcanzarlo.",
    "About": "Acerca",
    "Activating…": "Activando…",
    "Active": "Activo",
    "Add": "Añadir",
    "Add any CLI agent by executable name. StillOn matches the process and estimates activity from CPU time.":
        "Añade cualquier agente CLI por el nombre del ejecutable. StillOn detecta el proceso y estima la actividad según el tiempo de CPU.",
    "Add custom agent": "Añadir agente personalizado",
    "Administrator authorization": "Autorización de administrador",
    "Administrator authorization was cancelled or denied.":
        "La autorización de administrador se canceló o se denegó.",
    "Agents": "Agentes",
    "Agents are idle. Normal sleep settings restored.":
        "Los agentes están inactivos. Se ha restaurado el reposo normal.",
    "Agents watched": "Agentes supervisados",
    "Another tool has already disabled sleep on this Mac. StillOn will not change it unless you start protection.":
        "Otra herramienta ya ha desactivado el reposo en este Mac. StillOn no lo cambiará salvo que inicies la protección.",
    "Appearance": "Apariencia",
    "Approve StillOn in System Settings ▸ General ▸ Login Items & Extensions, then try again.":
        "Aprueba StillOn en Ajustes del Sistema ▸ General ▸ Inicio de sesión y extensiones, y vuelve a intentarlo.",
    "Asks for your administrator password once.": "Pide tu contraseña de administrador una vez.",
    "Attention Required": "Requiere atención",
    "Automatic": "Automático",
    "Automatic, but only while power, battery and thermal conditions are comfortable.":
        "Automático, pero solo cuando la alimentación, la batería y la temperatura son adecuadas.",
    "Available": "Disponible",
    "Back": "Atrás",
    "Battery": "Batería",
    "Battery is at %1$lld%%, at or below your %2$lld%% floor. Protection is blocked.":
        "La batería está al %1$lld%%, en o por debajo de tu límite del %2$lld%%. Protección bloqueada.",
    "Battery is at %1$lld%%, at or below your %2$lld%% floor. Protection stopped.":
        "La batería está al %1$lld%%, en o por debajo de tu límite del %2$lld%%. Protección detenida.",
    "Battery is at %lld%%. Smart mode keeps a 15%% reserve above your floor.":
        "La batería está al %lld%%. El modo Smart mantiene un 15%% de reserva por encima de tu límite.",
    "Battery is low (%lld%%).": "Batería baja (%lld%%).",
    "Built for macOS 14 Sonoma or later, universal for Apple silicon and Intel.":
        "Creada para macOS 14 Sonoma o posterior, universal para Apple silicon e Intel.",
    "CPU %lld%%": "CPU %lld%%",
    "Cancel": "Cancelar",
    "Cancel custom timer": "Cancelar temporizador personalizado",
    "Charging": "Cargando",
    "Claude Code and Codex CLI can report exact task boundaries through documented hooks. Other agents are observed through process activity, which is reported as estimated and never as a verified task state.":
        "Claude Code y Codex CLI pueden informar del inicio y el fin exactos de cada tarea mediante hooks documentados. Los demás agentes se observan por actividad del proceso, que se muestra como estimada y nunca como un estado verificado.",
    "Claude Code hooks installed. New sessions report exact task boundaries.":
        "Hooks de Claude Code instalados. Las nuevas sesiones informan del inicio y el fin exactos de cada tarea.",
    "Close your Mac. Keep your AI working.": "Cierra tu Mac. Que tu IA siga trabajando.",
    "Closed lid needs setup": "Tapa cerrada: falta configurar",
    "Closed lid unavailable": "Tapa cerrada no disponible",
    "Closed-lid protection is not set up, so this Mac may sleep when the lid closes.":
        "La protección con tapa cerrada no está configurada, así que este Mac puede entrar en reposo al cerrar la tapa.",
    "Closed-lid protection is still on": "La protección con tapa cerrada sigue activa",
    "Closed-lid protection isn't set up": "La protección con tapa cerrada no está configurada",
    "Closed-lid protection verified.": "Protección con tapa cerrada verificada.",
    "Closed-lid protection was lost. StillOn could not re-establish it.":
        "Se perdió la protección con tapa cerrada. StillOn no pudo restablecerla.",
    "Closed-lid support available after setup": "Protección con tapa cerrada disponible tras configurarla",
    "Closed-lid support is ready.": "La protección con tapa cerrada está lista.",
    "Closed-lid support is unavailable": "La protección con tapa cerrada no está disponible",
    "Closed-lid support needs authorization": "La protección con tapa cerrada necesita autorización",
    "Closed-lid support ready": "Protección con tapa cerrada lista",
    "Closed-lid support unavailable": "Protección con tapa cerrada no disponible",
    "Closing the lid is different: macOS asks the hardware to sleep regardless of assertions. Only the documented SleepDisabled power setting prevents it.":
        "Cerrar la tapa es distinto: macOS pide al hardware que entre en reposo aunque haya aserciones activas. Solo el ajuste documentado SleepDisabled lo impide.",
    "Codex already has a notify command. Add StillOn manually — see Settings ▸ Agents.":
        "Codex ya tiene un comando notify. Añade StillOn manualmente; consulta Ajustes ▸ Agentes.",
    "Codex notify hook installed.": "Hook notify de Codex instalado.",
    "Compact": "Compacto",
    "Connect": "Conectar",
    "Connect a power adapter.": "Conecta el adaptador de corriente.",
    "Connect a power adapter to keep this Mac awake.":
        "Conecta el adaptador de corriente para mantener este Mac despierto.",
    "Protection on battery is turned off in Settings.":
        "La protección con batería está desactivada en Ajustes.",
    "Connect your agents.": "Conecta tus agentes.",
    "Continue": "Continuar",
    "Copied": "Copiado",
    "Copy diagnostics": "Copiar diagnóstico",
    "Custom Length…": "Duración personalizada…",
    "Custom minutes": "Minutos personalizados",
    "Dark": "Oscuro",
    "Display name": "Nombre visible",
    "Enable %@": "Activar %@",
    "Enable StillOn": "Activar StillOn",
    "English": "Inglés",
    "Error": "Error",
    "Executable name (e.g. aider)": "Nombre del ejecutable (p. ej. aider)",
    "Finished": "Finalizado",
    "Found on this Mac": "Encontrado en este Mac",
    "General": "General",
    "Helper on disk": "Helper instalado",
    "Hook active": "Hook activo",
    "Hook event": "Evento de hook",
    "Hook installed": "Hook instalado",
    "Hook integration installed: task boundaries are exact":
        "Integración por hook instalada: el inicio y el fin de cada tarea son exactos",
    "Hook · %@": "Hook · %@",
    "Hooks are optional. Without them StillOn estimates activity from CPU time and labels it as estimated.":
        "Los hooks son opcionales. Sin ellos, StillOn estima la actividad por tiempo de CPU y la marca como estimada.",
    "Icon": "Icono",
    "Idle": "Inactivo",
    "Idle only": "Solo reposo",
    "Idle sleep blocked": "Reposo inactivo bloqueado",
    "Idle sleep is blocked with an IOKit power assertion. This is unprivileged and always available.":
        "El reposo por inactividad se bloquea con una aserción de energía de IOKit. No requiere privilegios y siempre está disponible.",
    "Idle sleep is blocked. Closing the lid will still sleep this Mac.":
        "El reposo por inactividad está bloqueado. Al cerrar la tapa, este Mac seguirá entrando en reposo.",
    "Idle sleep is prevented, but closing the lid may still sleep this Mac.":
        "Se evita el reposo por inactividad, pero cerrar la tapa aún puede dormir este Mac.",
    "Idle sleep normal": "Reposo inactivo normal",
    "Immediately": "Inmediatamente",
    "Inactive": "Inactivo",
    "Infinity": "Infinito",
    "Install": "Instalar",
    "Install closed-lid helper?": "¿Instalar el helper de tapa cerrada?",
    "Install closed-lid support": "Instalar protección con tapa cerrada",
    "Install hook": "Instalar hook",
    "Installation already in progress.": "Ya hay una instalación en curso.",
    "Installed": "Instalado",
    "Integration disabled": "Integración desactivada",
    "Keep Mac Awake": "Mantener el Mac despierto",
    "Keep awake for": "Mantener despierto durante",
    "Keep your agents running when you close the lid.":
        "Tus agentes siguen trabajando aunque cierres la tapa.",
    "Launch at login": "Abrir al iniciar sesión",
    "Lid ready": "Tapa lista",
    "Light": "Claro",
    "Limited Support": "Compatibilidad limitada",
    "Limited protection": "Protección limitada",
    "Logo": "Logotipo",
    "Low Power Mode is on, so macOS may throttle your agents.":
        "El modo de bajo consumo está activo, así que macOS puede ralentizar tus agentes.",
    "Manual": "Manual",
    "Manual command": "Comando manual",
    "Maximum protection duration": "Duración máxima de protección",
    "Maximum protection duration reached (%lld min).":
        "Se alcanzó la duración máxima de protección (%lld min).",
    "Maximum session %lld min.": "Sesión máxima: %lld min.",
    "Meet StillOn.": "Conoce StillOn.",
    "Minimum battery level": "Nivel mínimo de batería",
    "Mode": "Modo",
    "Never keep a working MacBook inside a bag or a closed compartment, even with StillOn active.":
        "Nunca dejes un MacBook trabajando dentro de una mochila o un compartimento cerrado, ni siquiera con StillOn activo.",
    "Never keep a working MacBook inside a bag or closed compartment.":
        "Nunca dejes un MacBook trabajando dentro de una mochila o un compartimento cerrado.",
    "No": "No",
    "No agents enabled": "No hay agentes activados",
    "No events yet.": "Todavía no hay eventos.",
    "No hook": "Sin hook",
    "No limit": "Sin límite",
    "No power mechanism could be activated.": "No se pudo activar ningún mecanismo de energía.",
    "No signal": "Sin señal",
    "Normal sleep settings restored.": "Se ha restaurado el reposo normal.",
    "Not detected": "No detectado",
    "Not installed": "No instalado",
    "Not running": "No está en ejecución",
    "Off": "Desactivado",
    "On": "Activado",
    "One switch. StillOn does the rest.": "Un interruptor. StillOn hace el resto.",
    "One-time administrator approval.": "Requiere una autorización de administrador.",
    "Open": "Abrir",
    "Paused by you. Turn the switch on to resume.":
        "En pausa por ti. Activa el interruptor para reanudar.",
    "Power": "Energía",
    "Power adapter": "Adaptador de corriente",
    "Prevent idle sleep while your agents work.":
        "Evita el reposo por inactividad mientras trabajan tus agentes.",
    "Privileged channel": "Canal privilegiado",
    "Privileged helper (XPC)": "Helper privilegiado (XPC)",
    "Process activity": "Actividad del proceso",
    "Process open · no activity": "Proceso abierto · sin actividad",
    "Process started just now": "Proceso iniciado ahora mismo",
    "Protect for a fixed period.": "Protege durante un periodo fijo.",
    "Protect until you turn it off.": "Protege hasta que lo desactives.",
    "Protect while a supported AI agent is working.":
        "Protege mientras trabaja un agente de IA compatible.",
    "Protected": "Protegido",
    "Protected for %@": "Protegido durante %@",
    "Protection could not be enabled.": "No se pudo activar la protección.",
    "Protection ended": "Protección finalizada",
    "Protection mode: %@": "Modo de protección: %@",
    "Protection needs your attention.": "La protección requiere tu atención.",
    "Battery protection is off in Settings.":
        "Protección con batería desactivada en Ajustes.",
    "Protection paused": "Protección en pausa",
    "Protection status: %@": "Estado de la protección: %@",
    "Protection stopped": "Protección detenida",
    "Protection stopped.": "Protección detenida.",
    "Protection stops when the battery reaches this level and the adapter is not connected.":
        "La protección se detiene cuando la batería llega a este nivel y el adaptador no está conectado.",
    "Protection verified. Your Mac stays awake with the lid closed.":
        "Protección verificada. Tu Mac sigue despierto con la tapa cerrada.",
    "Quit StillOn": "Salir de StillOn",
    "Ready when you are": "Listo cuando quieras",
    "Recommended. Turns protection on and off with your agents.":
        "Recomendado. Activa y desactiva la protección con tus agentes.",
    "Recovered protection from a previous session.":
        "Protección recuperada de una sesión anterior.",
    "Release delay after a task ends": "Retardo al liberar tras terminar una tarea",
    "Remove": "Eliminar",
    "Remove %@": "Eliminar %@",
    "Remove helper": "Eliminar helper",
    "Remove hook": "Eliminar hook",
    "Remove the helper?": "¿Eliminar el helper?",
    "Removes preferences and the privileged helper. Agent hooks are left in place so you can remove them individually.":
        "Elimina las preferencias y el helper privilegiado. Los hooks de agentes se mantienen para que puedas quitarlos uno a uno.",
    "Reset": "Restablecer",
    "Reset StillOn": "Restablecer StillOn",
    "Reset StillOn?": "¿Restablecer StillOn?",
    "Reset…": "Restablecer…",
    "Restore": "Restaurar",
    "Restore normal sleep settings now.": "Restaura ahora el reposo normal.",
    "Restore power defaults": "Restaurar valores de energía",
    "Running": "En ejecución",
    "Running for %@": "En ejecución desde hace %@",
    "Running on battery with the lid closed drains power quickly.":
        "Funcionar con batería y la tapa cerrada agota la batería rápidamente.",
    "Running on battery. Protection drains power faster than usual.":
        "Funcionando con batería. La protección consume energía más rápido de lo habitual.",
    "Runtime": "En tiempo de ejecución",
    "ServiceManagement helper": "Helper de ServiceManagement",
    "Session ended": "Sesión finalizada",
    "Set Up": "Configurar",
    "Set up closed-lid support": "Configurar la protección con tapa cerrada",
    "Setting up…": "Configurando…",
    "Settings…": "Ajustes…",
    "Smart": "Smart",
    "Start": "Iniciar",
    "Stay on. Stay productive.": "Sigue activo. Sigue produciendo.",
    "Step %lld of 3": "Paso %lld de 3",
    "StillOn": "StillOn",
    "StillOn %@": "StillOn %@",
    "StillOn 1.0 ships in English. The interface is built with localization-ready strings for future releases.":
        "StillOn está disponible en inglés y español. Elige el idioma y reinicia la app para aplicarlo.",
    "StillOn Settings": "Ajustes de StillOn",
    "StillOn can hold the system's SleepDisabled power setting for you and restore it when the task ends.":
        "StillOn puede mantener por ti el ajuste de energía SleepDisabled del sistema y restaurarlo cuando termine la tarea.",
    "StillOn changes that one setting through a minimal privileged helper, verifies it by reading the system back, and restores the previous value when the task ends.":
        "StillOn cambia ese único ajuste mediante un helper privilegiado mínimo, lo verifica leyendo el estado del sistema y restaura el valor anterior al terminar la tarea.",
    "StillOn collects nothing. There is no analytics, no telemetry, no account and no network client in the app. It reads process names, CPU counters and the power state on this Mac, and stores its own settings in ~/Library/Application Support/StillOn.":
        "StillOn no recopila nada. No hay analítica, telemetría, cuentas ni cliente de red en la app. Lee nombres de procesos, contadores de CPU y el estado de energía de este Mac, y guarda sus propios ajustes en ~/Library/Application Support/StillOn.",
    "StillOn could not read the current sleep setting.":
        "StillOn no pudo leer el ajuste de reposo actual.",
    "StillOn could not start": "StillOn no pudo iniciarse",
    "StillOn installs a small helper that can change one power setting: keeping this Mac awake when the lid is closed. It is removed when you uninstall StillOn.":
        "StillOn instala un pequeño helper que puede cambiar un único ajuste de energía: mantener este Mac despierto con la tapa cerrada. Se elimina al desinstalar StillOn.",
    "StillOn is active": "StillOn está activo",
    "StillOn is built entirely with Apple frameworks: SwiftUI, AppKit, IOKit, ServiceManagement and UserNotifications. SF Symbols are provided by Apple under the SF Symbols license. No third-party code is bundled.":
        "StillOn está creada íntegramente con frameworks de Apple: SwiftUI, AppKit, IOKit, ServiceManagement y UserNotifications. Los SF Symbols los proporciona Apple bajo su licencia. No incluye código de terceros.",
    "StillOn lives in the menu bar and starts quietly.":
        "StillOn vive en la barra de menús y se inicia en silencio.",
    "StillOn looked for supported tools on this Mac. You can change this later.":
        "StillOn ha buscado herramientas compatibles en este Mac. Puedes cambiarlo más adelante.",
    "StillOn will remove its privileged helper and restore normal sleep settings.":
        "StillOn eliminará su helper privilegiado y restaurará el reposo normal.",
    "StillOn will restore normal sleep settings and delete its background helper. Closed-lid protection will stop working until you install it again.":
        "StillOn restaurará el reposo normal y eliminará su helper en segundo plano. La protección con tapa cerrada dejará de funcionar hasta que la instales de nuevo.",
    "StillOn — activating": "StillOn — activando",
    "StillOn — attention required": "StillOn — requiere atención",
    "StillOn — error": "StillOn — error",
    "StillOn — inactive": "StillOn — inactivo",
    "StillOn — limited protection": "StillOn — protección limitada",
    "StillOn — protection verified": "StillOn — protección verificada",
    "StillOn — unsupported": "StillOn — no compatible",
    "System": "Sistema",
    "System default": "Predeterminado del sistema",
    "Task finished": "Tarea finalizada",
    "The Mac is warm. Keep it on a hard, ventilated surface.":
        "El Mac está caliente. Colócalo sobre una superficie dura y ventilada.",
    "The closed-lid setting could not be restored.":
        "No se pudo restaurar el ajuste de tapa cerrada.",
    "The helper was installed but did not start. Restart your Mac and try again.":
        "El helper se instaló pero no arrancó. Reinicia tu Mac y vuelve a intentarlo.",
    "The menu bar glyph is a template image, so macOS tints it correctly in every menu bar, including with Reduce Transparency.":
        "El icono de la barra de menús es una imagen de plantilla, así que macOS lo tiñe correctamente en cualquier barra de menús, incluso con Reducir transparencia.",
    "The privileged helper did not respond.": "El helper privilegiado no respondió.",
    "The privileged helper is installed but not responding. Reinstall it from Settings ▸ Power.":
        "El helper privilegiado está instalado pero no responde. Reinstálalo desde Ajustes ▸ Energía.",
    "The privileged helper is not running.": "El helper privilegiado no está en ejecución.",
    "The system refused the idle-sleep assertion.":
        "El sistema rechazó la aserción de reposo por inactividad.",
    "Theme": "Tema",
    "This Mac cannot hold the closed-lid setting.":
        "Este Mac no puede mantener el ajuste de tapa cerrada.",
    "This Mac cannot keep running with the lid closed.":
        "Este Mac no puede seguir funcionando con la tapa cerrada.",
    "This Mac cannot stay awake with the lid closed.":
        "Este Mac no puede permanecer despierto con la tapa cerrada.",
    "This Mac does not expose the closed-lid power setting.":
        "Este Mac no expone el ajuste de energía de tapa cerrada.",
    "This agent has no hook mechanism. StillOn uses process activity.":
        "Este agente no tiene mecanismo de hook. StillOn usa la actividad del proceso.",
    "This restores normal sleep settings, removes the helper and clears all preferences. StillOn will show onboarding again.":
        "Esto restaura el reposo normal, elimina el helper y borra todas las preferencias. StillOn volverá a mostrar la introducción.",
    "This version of macOS does not report the SleepDisabled power setting. Closing the lid will always put this Mac to sleep.":
        "Esta versión de macOS no informa del ajuste de energía SleepDisabled. Cerrar la tapa siempre dormirá este Mac.",
    "Timer": "Temporizador",
    "Timer finished": "Temporizador finalizado",
    "Timer length": "Duración del temporizador",
    "Turn Protection Off": "Desactivar la protección",
    "Turn on integrations in Settings ▸ Agents.":
        "Activa las integraciones en Ajustes ▸ Agentes.",
    "Unknown": "Desconocido",
    "Unprotected": "Sin protección",
    "Unsupported": "No compatible",
    "Until the task ends": "Hasta que termine la tarea",
    "Verifying power settings…": "Verificando los ajustes de energía…",
    "Waiting": "En espera",
    "Waiting for Input": "Esperando entrada",
    "Welcome to StillOn": "Te damos la bienvenida a StillOn",
    "Working…": "Trabajando…",
    "Yes": "Sí",
    "You can apply the same setting yourself. StillOn will detect it and will not claim the setting as its own.":
        "Puedes aplicar el mismo ajuste tú mismo. StillOn lo detectará y no reclamará el ajuste como propio.",
    "Your AI agents keep running when you close the lid.":
        "Tus agentes de IA siguen funcionando aunque cierres la tapa.",
    "Your AI keeps working.": "Tu IA sigue trabajando.",
    "Your Mac follows its normal sleep settings.":
        "Tu Mac sigue sus ajustes de reposo normales.",
    "Your Mac stays awake with the lid closed.":
        "Tu Mac permanece despierto con la tapa cerrada.",
    "ends %@": "termina %@",
    "macOS did not confirm the closed-lid setting.":
        "macOS no confirmó el ajuste de tapa cerrada.",
    "macOS rejected the closed-lid setting.":
        "macOS rechazó el ajuste de tapa cerrada.",
    "macOS reports critical thermal pressure. Protection is blocked to let the Mac cool down.":
        "macOS informa de presión térmica crítica. Protección bloqueada para dejar que el Mac se enfríe.",
    "macOS reports critical thermal pressure. Protection stopped to let the Mac cool down.":
        "macOS informa de presión térmica crítica. Protección detenida para dejar que el Mac se enfríe.",
    "macOS requires administrator approval for the one power setting that survives a closed lid. StillOn installs a minimal helper limited to that setting.":
        "macOS requiere autorización de administrador para el único ajuste de energía que sobrevive a la tapa cerrada. StillOn instala un helper mínimo limitado a ese ajuste.",
    "macOS turned off closed-lid protection. Another app may manage sleep settings.":
        "macOS desactivó la protección con tapa cerrada. Puede que otra app gestione los ajustes de reposo.",
    "macOS will ask for your administrator password. StillOn installs a small signed background helper that can change exactly one power setting (SleepDisabled). It is removed when you uninstall StillOn.":
        "macOS te pedirá tu contraseña de administrador. StillOn instala un pequeño helper firmado en segundo plano que puede cambiar exactamente un ajuste de energía (SleepDisabled). Se elimina al desinstalar StillOn.",
    "min": "min",
    "sudo pmset -a disablesleep 1": "sudo pmset -a disablesleep 1",
    "sudo pmset -a disablesleep 0": "sudo pmset -a disablesleep 0",
    "sudo pmset -a disablesleep 1\nsudo pmset -a disablesleep 0":
        "sudo pmset -a disablesleep 1\nsudo pmset -a disablesleep 0",
    "v%@": "v%@",
    "·": "·",
    "—": "—",
    "Copyright © 2026 StillOn. All rights reserved.":
        "Copyright © 2026 StillOn. Todos los derechos reservados.",
    "com.stillon.helper": "com.stillon.helper",
    'About StillOn': 'Acerca de StillOn',
    'Active Agents': 'Agentes activos',
    'Agent details': 'Detalles de agentes',
    'Allow protection on battery': 'Permitir protección con batería',
    'Battery & power': 'Batería y energía',
    'Channel': 'Canal',
    'Closed-lid protection draws power even while the Mac is idle.': 'La protección con tapa cerrada consume energía incluso con el Mac inactivo.',
    'Custom agents': 'Agentes personalizados',
    'Detection quality': 'Calidad de detección',
    'Diagnostics': 'Diagnóstico',
    'Display hook evidence, estimated CPU activity and durations in the popover.': 'Muestra la evidencia de hooks, la actividad estimada de CPU y las duraciones en el panel.',
    'How StillOn keeps this Mac awake, and the limits that keep it safe.': 'Cómo mantiene StillOn este Mac despierto y los límites que lo mantienen a salvo.',
    'How it works': 'Cómo funciona',
    'Integrations': 'Integraciones',
    'Language': 'Idioma',
    'Licenses': 'Licencias',
    'Lid': 'Tapa',
    'Limits': 'Límites',
    'Local notifications only. Nothing leaves this Mac.': 'Solo notificaciones locales. Nada sale de este Mac.',
    'Menu bar': 'Barra de menús',
    'Never start protection unless the Mac is plugged in.': 'No iniciar la protección salvo que el Mac esté enchufado.',
    'Notifications': 'Notificaciones',
    'Notify me about protection': 'Notificarme sobre la protección',
    'Privacy': 'Privacidad',
    'Protection mode': 'Modo de protección',
    'Quit': 'Salir',
    'Require power adapter': 'Requerir adaptador de corriente',
    'Settings': 'Ajustes',
    'Show activity details': 'Mostrar detalles de actividad',
    'SleepDisabled': 'SleepDisabled',
    'Startup': 'Inicio',
    'Startup, protection behavior and notifications.': 'Inicio, comportamiento de la protección y notificaciones.',
    'StillOn follows the system by default and adapts to Light and Dark Mode.': 'StillOn sigue el sistema por defecto y se adapta al modo claro y oscuro.',
    'StillOn only observes process names, CPU counters and — when you install them — hook events. It never reads prompts, code or transcripts.': 'StillOn solo observa nombres de procesos, contadores de CPU y, cuando los instalas, eventos de hooks. Nunca lee prompts, código ni transcripciones.',
    'Theme': 'Tema',
    'Turn protection on while a supported agent is executing a task.': 'Activa la protección mientras un agente compatible ejecuta una tarea.',
    'Your agents keep running': 'Tus agentes siguen trabajando',
    'StillOn keeps the Mac awake while Claude Code, Codex CLI or another agent is working.': 'StillOn mantiene el Mac despierto mientras Claude Code, Codex CLI u otro agente está trabajando.',
    'The lid is the hard part': 'La tapa es lo difícil',
    'macOS sleeps a laptop when the lid closes, even if an app asked it not to. StillOn uses the one documented setting that prevents it — verified, never assumed.': 'macOS duerme un portátil al cerrar la tapa, aunque una app haya pedido lo contrario. StillOn usa el único ajuste documentado que lo impide, verificado y nunca supuesto.',
    'Safe by design': 'Seguro por diseño',
    'Battery floors, thermal checks and an automatic restore keep your Mac out of trouble.': 'Los límites de batería, las comprobaciones térmicas y una restauración automática mantienen tu Mac a salvo.',
    'Idle sleep': 'Reposo por inactividad',
    'Blocked with a standard IOKit assertion. No permissions required.': 'Bloqueado con una aserción estándar de IOKit. No requiere permisos.',
    'Closed lid': 'Tapa cerrada',
    'Needs a one-time administrator approval for a helper that changes exactly one power setting.': 'Requiere una autorización de administrador para un helper que cambia exactamente un ajuste de energía.',
    'Safety': 'Seguridad',
    'StillOn stops below your battery floor, on critical thermal pressure, and never claims more than the Mac can do.': 'StillOn se detiene por debajo de tu límite de batería y con presión térmica crítica, y nunca promete más de lo que el Mac puede hacer.',
    'Idle sleep normal': 'Reposo normal',
    'Idle sleep blocked': 'Reposo bloqueado',
    'Closed lid needs setup': 'Tapa: configurar',
    'Closed lid unavailable': 'Tapa no disponible',

    "Relaunch": "Reiniciar",
    "Relaunch StillOn to apply the language.": "Reinicia StillOn para aplicar el idioma.",
    "StillOn is available in English and Spanish.": "StillOn está disponible en inglés y español.",

    "Ready": "Listo",
    "Setup": "Configurar",
    "Open": "Abierto",
    "Closed": "Cerrado",

    "Hook-based: exact start and end of every task.": "Basado en hooks: inicio y fin exactos de cada tarea.",
    "Notify hook where configured, process activity otherwise.": "Hook notify cuando está configurado; en caso contrario, actividad del proceso.",
    "Process activity only. Task boundaries are estimated.": "Solo actividad del proceso. El inicio y el fin de cada tarea son estimados.",
    "Custom process match. Task boundaries are estimated.": "Coincidencia por proceso personalizado. El inicio y el fin de cada tarea son estimados.",

    "%lld working": "%lld trabajando",

    "estimated": "estimado",
    "verified": "verificado",

    "Battery %1$lld%% (floor %2$lld%%). Protection stopped.": "Batería al %1$lld%% (límite %2$lld%%). Protección detenida.",
    "Battery %1$lld%% (floor %2$lld%%). Protection blocked.": "Batería al %1$lld%% (límite %2$lld%%). Protección bloqueada.",
    "On battery. Protection drains faster.": "Con batería, la protección consume más.",
    "On battery with the lid closed: drains fast.": "Tapa cerrada con batería: se agota rápido.",
    "Critical thermal pressure. Protection stopped.": "Presión térmica crítica. Protección detenida.",
    "Critical thermal pressure. Protection blocked.": "Presión térmica crítica. Protección bloqueada.",
    "The Mac is warm. Keep it ventilated.": "El Mac está caliente. Mantenlo ventilado.",
    "Low Power Mode may throttle your agents.": "El modo de bajo consumo puede ralentizar.",
    "Never keep it in a bag or unventilated space.": "No lo dejes en una mochila ni sin ventilación.",

    "Off. Use the main switch to protect manually.": "Desactivada. Usa el interruptor principal para proteger manualmente.",
    "Paused until the current task ends.": "En pausa hasta que termine la tarea actual.",
    "Manual hold. Automatic protection resumes with the next task.": "Control manual. La protección automática seguirá con la próxima tarea.",

    "The timer is set. Turn the switch on to start.": "El temporizador está definido. Activa el interruptor para empezar.",
    "Turn it on to keep this Mac awake, even with the lid closed.": "Actívalo para mantener este Mac despierto, incluso con la tapa cerrada.",
    "Turn it on to prevent idle sleep while your agents work.": "Actívalo para evitar el reposo mientras trabajan tus agentes.",
    "Turn on “Keep Mac Awake” whenever you need it, or pick a timer (15 minutes to 24 hours). Agents are listed for context, but only you start protection.": "Activa «Mantener el Mac despierto» cuando lo necesites o elige un temporizador (de 15 minutos a 24 horas). Los agentes se muestran como referencia, pero solo tú inicias la protección.",
    "You decide when. A timer handles the rest.": "Tú decides cuándo. El temporizador hace el resto.",
    "Your Mac stays awake until you turn it off or the timer ends.": "Tu Mac permanece despierto hasta que lo desactives o termine el temporizador.",

    "AI Agent": "Agente de IA",
    "No AI agent is working": "Ningún agente de IA está trabajando",
    "It appears here while it runs.": "Aparecerá aquí mientras esté en ejecución.",

    "OpenCode plugin installed. New turns report exact start and end.": "Plugin de OpenCode instalado. Los nuevos turnos informan del inicio y el fin exactos.",
    "Plugin-based: exact start and end of every turn.": "Basado en plugin: inicio y fin exactos de cada turno.",
    "No supported agents were detected. You can add custom agents later in Settings ▸ Agents.": "No se detectaron agentes compatibles. Puedes añadir agentes personalizados más adelante en Ajustes ▸ Agentes.",

    "By Adrián Fernández Murias": "Hecho por Adrián Fernández Murias",

    "Protection is off": "Protección desactivada",
    "Turn on “Allow protection on battery” in Settings ▸ Power, or connect the charger.":
        "Activa «Permitir protección con batería» en Ajustes ▸ Energía, o conecta el cargador.",
    "Battery is low": "Batería baja",
    "Charge above the battery floor or connect the charger.":
        "Carga por encima del límite de batería o conecta el cargador.",
    "The Mac is too hot": "El Mac está demasiado caliente",
    "Let the Mac cool down, then try again.": "Deja que el Mac se enfríe y vuelve a intentarlo.",
    "Open power settings": "Abrir ajustes de energía",
    "Made by Adrián · v%@":
        "Hecho por Adrián · v%@",
    "Open the author’s GitHub profile":
        "Abrir el perfil de GitHub del autor",
    "Made by %@. Open GitHub profile":
        "Hecho por %@. Abrir perfil de GitHub",
    "By":
        "Hecho por",
    "GitHub profile":
        "Perfil de GitHub",
    "Source code":
        "Código fuente",
    "Invalid duration “%@”. Use minutes (90, 90m), hours (2h) or both (1h30m), up to 24 h.":
        "Duración no válida: “%@”. Usa minutos (90, 90m), horas (2h) o ambos (1h30m), hasta 24 h.",
    "Off. StillOn is not running.":
        "Apagado. StillOn no está abierto.",
    "Could not launch StillOn.":
        "No se pudo abrir StillOn.",
    "StillOn did not answer. Is it running, and is this the same copy of the app?":
        "StillOn no ha respondido. ¿Está abierto, y es la misma copia de la app?",
    "Your agents finished":
        "Tus agentes han terminado",
    "Your agents finished. Turning off at %@.":
        "Tus agentes han terminado. Se apagará a las %@.",
    "Turns off %lld min after your agents finish.":
        "Se apaga %lld min después de que terminen tus agentes.",
    "When agents finish":
        "Cuando terminen los agentes",
    "Turn off when my agents finish":
        "Apagar cuando terminen mis agentes",
    "Once every agent that was working stops, StillOn waits a few minutes and restores normal sleep. Agents never turn protection on.":
        "Cuando todos los agentes que estaban trabajando paran, StillOn espera unos minutos y restaura el reposo normal. Los agentes nunca activan la protección.",
    "Wait before turning off":
        "Esperar antes de apagar",
    "Works best with hooks installed: they report exactly when a task ends. Without them, StillOn estimates from CPU activity.":
        "Funciona mejor con los hooks instalados: indican exactamente cuándo termina una tarea. Sin ellos, StillOn lo estima por el uso de CPU.",
    "StillOn is still starting. Try again in a moment.":
        "StillOn todavía se está iniciando. Vuelve a intentarlo en un momento.",
    "Off. This Mac sleeps normally.":
        "Apagado. Este Mac reposa con normalidad.",
    "On. This Mac stays awake, even with the lid closed.":
        "Activado. Este Mac sigue despierto, incluso con la tapa cerrada.",
    "On. Idle sleep is blocked; closing the lid will still sleep this Mac.":
        "Activado. El reposo por inactividad está bloqueado; si cierras la tapa, el Mac se dormirá igualmente.",
    "Timer ends at %@.":
        "El temporizador termina a las %@.",
    "Keep Mac Awake":
        "Mantener el Mac despierto",
    "Turns StillOn on, until you turn it off or for the minutes you choose.":
        "Activa StillOn hasta que lo apagues o durante los minutos que elijas.",
    "Minutes":
        "Minutos",
    "Leave empty to stay on until you turn it off.":
        "Déjalo vacío para que siga activo hasta que lo apagues.",
    "Keep Mac awake for ${minutes} minutes":
        "Mantener el Mac despierto durante ${minutes} minutos",
    "Allow Mac to Sleep":
        "Permitir que el Mac repose",
    "Turns StillOn off and restores normal sleep.":
        "Desactiva StillOn y restaura el reposo normal.",
    "Is StillOn On?":
        "¿Está StillOn activado?",
    "Returns whether StillOn is keeping this Mac awake.":
        "Indica si StillOn mantiene este Mac despierto.",
    "Allow Sleep":
        "Permitir reposo",
    "StillOn Status":
        "Estado de StillOn",

}


def main() -> int:
    with open(KEYS_FILE, encoding="utf-8") as handle:
        keys = [line for line in handle.read().split("\n") if line]

    unique = []
    seen = set()
    for key in keys:
        if key and key not in seen:
            seen.add(key)
            unique.append(key)

    # Custom components take String parameters, so their literals are not seen
    # by the extractor. Include everything the translation map knows about.
    for key in ES:
        if key and key not in seen:
            seen.add(key)
            unique.append(key)
    unique.sort()

    missing = [key for key in unique if key not in ES]
    strings = {}
    for key in unique:
        if key == "":
            continue
        value = ES.get(key)
        entry = {}
        if value is not None and value != key:
            entry["localizations"] = {
                "es": {"stringUnit": {"state": "translated", "value": value}}
            }
        strings[key] = entry

    payload = {
        "sourceLanguage": "en",
        "strings": strings,
        "version": "1.0",
    }
    with open(OUT, "w", encoding="utf-8") as handle:
        json.dump(payload, handle, ensure_ascii=False, indent=2, sort_keys=True)
        handle.write("\n")

    print(f"wrote {OUT}")
    print(f"keys: {len(unique)}  translated: {len(unique) - len(missing) - 1}  missing: {len(missing)}")
    for key in missing:
        print("  MISSING:", repr(key))
    return 0


if __name__ == "__main__":
    sys.exit(main())
