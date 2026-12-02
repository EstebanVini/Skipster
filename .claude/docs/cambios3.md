Necesito que realices estos cambios:

1. Agregar estas opciones antes de iniciar la partida:
	- Playlists invertidas (que un equipo adivine canciones de las playlists del otro equipo únicamente)
	- Plylists mezcladas (que todas las playlists se mezclen y las canciones se elijan aleatoriamente)
	- Playlists propias (que solo le salgan canciones de su propias playlists)
	- Modo "Trivia" (que no hayan turnos como tal, que cada turno, mientras se reproduce la canción o después de que se reproduzca, todos los equipos tengan un botón rojo y lo tengan que presionar para responder, el que lo presione primero es el que tendrá el turno, si contesta incorrectamente o no logra situarlo correctamente en la línea del tiempo perderá puntos y el turno y el resto de equipos podrán hacer robo de puntos)
	

2. También en el lobby que se pueda modificar el objetivo de puntos, por defecto es 1000 (la cantidad que cada equipo necesita para ganar) pero además también haya un objetivo de cartas, si llegas al objetivo de cartas pero no al de puntos, tienes que seguir hasta cumplir con ambos o activar que solo sea 1 objetivo (puntos o cartas). y todos los ajustes de la partida se tienen que hacer en el lobby de la partida, no antes en la pantalla de inicio

3. Al unirse un equipo, que automáticamente su nombre sea Equipo # (Siendo # el órden en el que se unieron al lobby) pero que sea editable

4. Que no aparezca la cantidad de canciones inválidas cuando añades una playlist y que en el background vuelva a intentar obtener los datos de cada canción si es que falló por alguna razón 

5. Que sea posible buscar y agregar jugadores ya registrados previamente que estén almacenados en la base de datos y que se una el jugador con todas sus playlists ya registradas. Si se agrega una playlist y el owner coincide exactamente con un jugador previamente registrado, que esa playlist se asocie a ese owner además de las playlists que ya había registrado anteriormente

6. Quita el texto "Ordena las canciones en tu línea del tiempo" de la pantalla de inicio

7. Quita la animación de "rebote" en el botón de "crear partida" pero deja el diseño, se ve bien

8. Cuando un equipo quiere robar puntos y adivina correctamente, aún así tiene que colocar la canción robada en su línea del tiempo y si se equivoca pierde la canción y pierde puntos.

9. Que el skip sea más caro en puntos.

10. Que adivinar título y artista te de 1 skip 

11. Que robar puntos cueste puntos y si no tienes suficientes no puedes robar. Si intentas robar puntos y no aciertas se te restan puntos.

12. Que cuando un equipo no adivine correctamente, los otros equipos solo tengan 5 segundos para decidir si roban puntos o no, si se acaba el tiempo el siguiente turno empieza automáticamente.

13. Si hay 2 tarjetas del mismo año y adivino otra canción que va después de ese año y elijo la primera (la siguiente es del mismo año), tendría que dárme por buena y agregar la canción después de ambas tarjetas con el mismo año, la está dando por mala, corríjelo.

[INSTRUCCIONES PARA EL MODELO]

Lee la lista de cambios que te presenté y genera un plan para implementarlos utilizando a los agentes de este proyecto y generando código con las directivas del agente ponytail.

Si llegas al límite de créditos en esta sesión genera un archivo .md con los avances y lo que faltó terminar para que en una siguiente sesión se termine, se muy específico y ejecuta el comando "apagar" el la terminal para apagar el equipo, es un atajo que yo creé

Una vez que termines el plan de implementación orquesta a los agentes para realizar los cambios hasta que funcione y lo puedas probar y realiza una prueba con 3 navegadores para confirmar que funciona correctamente 

Documenta los cambios realizados dentro de .claude/docs/cambios

Una vez que termines los cambios y los hayas probado, haz commit y push en el repositorio 

Cuando termines recompila el apk y reinstálala en el emulador 