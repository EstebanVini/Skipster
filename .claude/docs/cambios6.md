Necesito que realices estos cambios:

1. El juego es muy poco autoexplicativo, al iniciar la partida a veces el host y los equipos no saben cómo usar usar bien la aplicaicón. Me gustaría agregar un "tutorial" mientras vas jugando. Quiero que en la primera ronda, en cada turno haya un tipo de tutorial en el que la pantalla se ponga opaca y con una flecha que rebota vaya diciendo qué tiene que hacer o algo similar. Que a todos les salga este turorial (Tanto a los equipos como al host) y además que en el lobby se pueda activar o desactivar este Recorrido Guiado (por defecto tiene que estar activado). (mientras al host le sale el recorrido guiado, el contador de 30 segundos no tiene que bajar para no afectar los turnos).

2. Que haya una opción en el lobby para "pasar el host" para que los equipos puedan ir pasando el celular del host y que no tenga que haber una persona que solo juegue de host, además para que mientras pasas el celular, el otro equipo no vea cuál es la siguiente canción. (esto también tiene que venir en el recorrido guidado).

3. Elimina por completo el caché en redis. Es mucho mejor que directamente consulte a la base de datos porque las canciones se van a estar procesando en segundo plano. Mejor que consulte directamente a la base de datos. 

4. Que cada partida vaya llevando registro de qué canciones van saliendo para evitar que se repitan (si es que la misma canción está en varias playlists diferentes).

5. En el lobby de la partida, los menús desplegables sigen estando desplegados o "abiertos" por default. Deberían estar cerrados o plegados por default.


[INSTRUCCIONES PARA EL MODELO]

Lee la lista de cambios que te presenté y genera un plan para implementarlos utilizando a los agentes de este proyecto y generando código con las directivas del agente ponytail.

Si llegas al límite de créditos en esta sesión genera un archivo .md con los avances y lo que faltó terminar para que en una siguiente sesión se termine, se muy específico y ejecuta el comando "apagar" el la terminal para apagar el equipo, es un atajo que yo creé

Una vez que termines el plan de implementación orquesta a los agentes para realizar los cambios hasta que funcione y lo puedas probar y realiza una prueba con 3 navegadores para confirmar que funciona correctamente 

Documenta los cambios realizados dentro de .claude/docs/cambios

Una vez que termines los cambios y los hayas probado, haz commit y push en el repositorio, en la rama main

Si es necesario, recompila la app de flutter en modo release para que pueda instalar la apk en mi teléfono

Cuando termines, conéctate al servidor por ssh y aplica los cambios 
