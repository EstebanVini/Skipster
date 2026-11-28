// Corre solo al crear el volumen. Usuario de la app con permisos mínimos (no root).
db.getSiblingDB("skipster").createUser({
  user: "skipster_app",
  pwd: process.env.MONGO_APP_PASSWORD,
  roles: [{ role: "readWrite", db: "skipster" }],
});
