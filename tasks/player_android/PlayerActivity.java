// SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
// SPDX-License-Identifier: AGPL-3.0-or-later

package org.setdef.fledge.host;

import android.content.Intent;
import android.database.Cursor;
import android.net.Uri;
import android.os.Bundle;
import android.provider.OpenableColumns;
import android.util.Log;
import java.io.File;
import java.io.IOException;
import java.io.InputStream;
import java.nio.file.Files;
import org.libsdl.app.SDLActivity;

/**
 * The activity of Lota's app, which plays a .lota that Android opens it
 * with, as love-android's GameActivity plays a .love (app/src/main/java/
 * org/love2d/android/GameActivity.java at 1c89bb0b2e, lines 93-133,
 * 359-378, and 419-432). A game's own app keeps MainActivity, and opens no
 * file.
 *
 * <p>LÖVE is given a content:// URI as it is. Lota's program is given the
 * path of a copy instead, since Lota unpacks a game's Ruby from a file it
 * can read by path (Lota::Archive), and since the copy has the file's
 * name, under which the game saves.
 */
public class PlayerActivity extends MainActivity {
    // The folder of the cache that holds the copies, one folder each, so
    // that no copy overwrites one a running game has open.
    private static final String COPIES = "opened";

    private Uri opened;

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        Intent intent = getIntent();
        opened = gameIn(intent);
        // SDLActivity would send the game the URI's path, which names no
        // file, as a dropped one.
        intent.setData(null);
        delete(new File(getCacheDir(), COPIES));
        super.onCreate(savedInstanceState);
    }

    // Called on SDL's thread, so a large file's copy holds up no screen.
    @Override
    protected String[] getArguments() {
        return opened == null ? new String[0] : new String[] {pathOf(opened)};
    }

    // A game opened while the app runs reaches it as a dropped file, which
    // the no-game screen starts, and a game hears as Lota.filedropped.
    @Override
    protected void onNewIntent(Intent intent) {
        super.onNewIntent(intent);
        Uri uri = gameIn(intent);
        if (uri != null && !mBrokenLibraries) {
            new Thread(() -> SDLActivity.onNativeDropFile(pathOf(uri))).start();
        }
    }

    // The file an intent opens: the one viewed, or the one shared, or null.
    private static Uri gameIn(Intent intent) {
        Uri uri = Intent.ACTION_SEND.equals(intent.getAction())
            ? (Uri) intent.getParcelableExtra(Intent.EXTRA_STREAM)
            : intent.getData();
        if (uri == null) {
            return null;
        }
        String scheme = uri.getScheme();
        return "content".equals(scheme) || "file".equals(scheme) ? uri : null;
    }

    // The path of a copy of the file at uri, or, when it can't be read,
    // the URI itself, which Lota then shows that it cannot load.
    private String pathOf(Uri uri) {
        try (InputStream in = getContentResolver().openInputStream(uri)) {
            File copies = new File(getCacheDir(), COPIES);
            Files.createDirectories(copies.toPath());
            File copy = new File(Files.createTempDirectory(copies.toPath(), "game").toFile(), nameOf(uri));
            Files.copy(in, copy.toPath());
            return copy.getPath();
        } catch (IOException | RuntimeException e) {
            // Another app's provider answers here, and may throw anything.
            Log.e(getPackageName() + ".host", "could not read " + uri, e);
            return uri.toString();
        }
    }

    // The file's name, from the app that provides it, so it is no path, and
    // ending in .lota: Lota runs a path ending in .rb as a Ruby program.
    private String nameOf(Uri uri) {
        String name = null;
        if ("content".equals(uri.getScheme())) {
            try (Cursor cursor = getContentResolver().query(uri, new String[] {OpenableColumns.DISPLAY_NAME}, null, null, null)) {
                if (cursor != null && cursor.moveToFirst()) {
                    name = cursor.getString(0);
                }
            } catch (RuntimeException e) {
                Log.w(getPackageName() + ".host", "no name for " + uri, e);
            }
        }
        if (name == null) {
            name = uri.getLastPathSegment();
        }
        name = name == null ? "" : new File(name.replace('\0', '_')).getName();
        if (name.isEmpty() || name.equals(".") || name.equals("..")) {
            name = "game";
        }
        return name.endsWith(".lota") ? name : name + ".lota";
    }

    private static void delete(File file) {
        File[] children = file.listFiles();
        if (children != null) {
            for (File child : children) {
                delete(child);
            }
        }
        file.delete();
    }
}
