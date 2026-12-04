Necesito que realices estos cambios:

1. Hay un problema, no estoy pudiendo iniciar partidas. Si el host es mi teléfono android con el apk instalado, si logro crear el lobby pero después no se puede unir nadie y si directamente creo el la partida desde mi navegador, ni siquiera llego al lobby. Qué está pasando?? has pruebas conectándote al servidor productivo y revisa los logs en docker. En el navegador estoy recibiendo este error: Bad room state: FormatException: Invalid settings
2main.dart.js:32253 Bad room state: FormatException: Invalid settings

2. Hay un bug, cuando sales de la aplicación durante una partida, en la página de inicio se bugea y aparece una tarjeta con 1 sola columna de una sola letra y el texto en vertical como se ve en esta imágen .claude/docs/WhatsApp Image 2026-12-03 at 10.17.45 PM.jpeg

[INSTRUCCIONES PARA EL MODELO]

Lee la lista de cambios que te presenté y genera un plan para implementarlos utilizando a los agentes de este proyecto y generando código con las directivas del agente ponytail.

Si llegas al límite de créditos en esta sesión genera un archivo .md con los avances y lo que faltó terminar para que en una siguiente sesión se termine, se muy específico y ejecuta el comando "apagar" el la terminal para apagar el equipo, es un atajo que yo creé

Una vez que termines el plan de implementación orquesta a los agentes para realizar los cambios hasta que funcione y lo puedas probar y realiza una prueba con 3 navegadores para confirmar que funciona correctamente 

Documenta los cambios realizados dentro de .claude/docs/cambios

Una vez que termines los cambios y los hayas probado, haz commit y push en el repositorio, en la rama main

Si es necesario, recompila la app de flutter en modo release para que pueda instalar la apk en mi teléfono y para subirlo a playstore un un .aab

Cuando termines, conéctate al servidor por ssh y aplica los cambios 
