Necesito que realices estos cambios:

1. Que no salga el botón "cerrar e iniciar" hasta que acabe el preview de la canción. Y que el botón "Cerrar e iniciar" cambie a "Iniciar cuenta regresiva"

2. Que si el equipo al que le toca contestar usa una ficha de skip, que se cierre la ventana de preview y salga el botón de nuevo para abrirla y reproducir la nueva canción. 

3. Que durante la partida, el host pueda quitar o agregar alguna playlist (esto significa que en ese momento se tiene que modificar la cola de canciones)

4. Que no se pueda hacer "skip" con puntos, que únicamente se puedan utilizar las fichas de skip


[INSTRUCCIONES PARA EL MODELO]

Lee la lista de cambios que te presenté y genera un plan para implementarlos utilizando a los agentes de este proyecto y generando código con las directivas del agente ponytail.

Si llegas al límite de créditos en esta sesión genera un archivo .md con los avances y lo que faltó terminar para que en una siguiente sesión se termine, se muy específico y ejecuta el comando "apagar" el la terminal para apagar el equipo, es un atajo que yo creé

Una vez que termines el plan de implementación orquesta a los agentes para realizar los cambios hasta que funcione y lo puedas probar y realiza una prueba con 3 navegadores para confirmar que funciona correctamente. crea una partida y utiliza los navegadores para las playlists utiliza las del jugador skipss43 que ya está registrado en ambos equipos y simula una partida completa para probar que funcione correctamente la aplicación (la partida que sea a 3 cartas y a 150 puntos para que no se tarde demasiado)

Documenta los cambios realizados dentro de .claude/docs/cambios

Una vez que termines los cambios y los hayas probado, haz commit y push en el repositorio, en la rama main

Si es necesario, recompila la app de flutter en modo release para que pueda instalar la apk en mi teléfono y para subirlo a playstore un un .aab

Cuando termines, conéctate al servidor por ssh y aplica los cambios 

usuario: ubuntu
pwd: 01092001
ip: 192.168.100.28