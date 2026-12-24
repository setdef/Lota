// SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
// SPDX-License-Identifier: AGPL-3.0-or-later

#ifndef LOTA_NATIVE_AUDIO_SESSION_IOS_H
#define LOTA_NATIVE_AUDIO_SESSION_IOS_H

// Gives the audio session the category in the app's Info.plist under
// LotaAudioSessionCategory, and returns whether it did. It returns false
// with *problem null for an app without one, and with *problem saying why
// for a name it does not know or a category iOS refuses.
extern "C" bool lota_apply_bundle_audio_category(const char **problem);

#endif // LOTA_NATIVE_AUDIO_SESSION_IOS_H
