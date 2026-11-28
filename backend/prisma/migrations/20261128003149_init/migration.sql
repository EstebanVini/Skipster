-- CreateTable
CREATE TABLE "playlists" (
    "id" VARCHAR(64) NOT NULL,
    "name" VARCHAR(255) NOT NULL,
    "owner" VARCHAR(255),
    "track_count" INTEGER NOT NULL DEFAULT 0,
    "last_synced_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "created_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "playlists_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "tracks" (
    "spotify_id" VARCHAR(64) NOT NULL,
    "title" VARCHAR(255) NOT NULL,
    "artist" VARCHAR(255) NOT NULL,
    "album" VARCHAR(255),
    "release_year" INTEGER,
    "duration_ms" INTEGER,
    "spotify_url" TEXT,
    "cover_url" TEXT,
    "enrichment_source" VARCHAR(32),
    "is_playable" BOOLEAN NOT NULL DEFAULT false,
    "updated_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "tracks_pkey" PRIMARY KEY ("spotify_id")
);

-- CreateTable
CREATE TABLE "playlist_tracks" (
    "playlist_id" VARCHAR(64) NOT NULL,
    "track_spotify_id" VARCHAR(64) NOT NULL,

    CONSTRAINT "playlist_tracks_pkey" PRIMARY KEY ("playlist_id","track_spotify_id")
);

-- CreateIndex
CREATE INDEX "playlist_tracks_track_spotify_id_idx" ON "playlist_tracks"("track_spotify_id");

-- AddForeignKey
ALTER TABLE "playlist_tracks" ADD CONSTRAINT "playlist_tracks_playlist_id_fkey" FOREIGN KEY ("playlist_id") REFERENCES "playlists"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "playlist_tracks" ADD CONSTRAINT "playlist_tracks_track_spotify_id_fkey" FOREIGN KEY ("track_spotify_id") REFERENCES "tracks"("spotify_id") ON DELETE CASCADE ON UPDATE CASCADE;
