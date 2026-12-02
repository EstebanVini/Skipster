-- AlterTable
ALTER TABLE "tracks" ADD COLUMN     "enrichment_attempts" INTEGER NOT NULL DEFAULT 0;

-- CreateTable
CREATE TABLE "players" (
    "id" UUID NOT NULL,
    "name" VARCHAR(255) NOT NULL,
    "created_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "players_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "player_playlists" (
    "player_id" UUID NOT NULL,
    "playlist_id" VARCHAR(64) NOT NULL,

    CONSTRAINT "player_playlists_pkey" PRIMARY KEY ("player_id","playlist_id")
);

-- CreateIndex
CREATE UNIQUE INDEX "players_name_key" ON "players"("name");

-- CreateIndex
CREATE INDEX "player_playlists_playlist_id_idx" ON "player_playlists"("playlist_id");

-- AddForeignKey
ALTER TABLE "player_playlists" ADD CONSTRAINT "player_playlists_player_id_fkey" FOREIGN KEY ("player_id") REFERENCES "players"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "player_playlists" ADD CONSTRAINT "player_playlists_playlist_id_fkey" FOREIGN KEY ("playlist_id") REFERENCES "playlists"("id") ON DELETE CASCADE ON UPDATE CASCADE;
