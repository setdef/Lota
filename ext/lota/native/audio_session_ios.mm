// SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
// SPDX-License-Identifier: AGPL-3.0-or-later

#import <AVFoundation/AVFoundation.h>
#import <Foundation/Foundation.h>

#include "native/audio_session_ios.h"

bool lota_apply_bundle_audio_category(const char **problem) {
  *problem = nullptr;
  @autoreleasepool {
    id name = [NSBundle.mainBundle objectForInfoDictionaryKey:@"LotaAudioSessionCategory"];
    if (name == nil || [name isEqual:@""]) {
      return false;
    }
    NSDictionary<NSString *, AVAudioSessionCategory> *categories = @{
      @"ambient" : AVAudioSessionCategoryAmbient,
      @"soloAmbient" : AVAudioSessionCategorySoloAmbient,
      @"playback" : AVAudioSessionCategoryPlayback,
    };
    AVAudioSessionCategory category = categories[name];
    if (category == nil) {
      *problem = "Info.plist's LotaAudioSessionCategory is not ambient, "
                 "soloAmbient, or playback, so Lota goes by t.audio.mixwithsystem";
      return false;
    }
    if (![AVAudioSession.sharedInstance setCategory:category error:nil]) {
      *problem = "iOS refused the audio session category in Info.plist's "
                 "LotaAudioSessionCategory";
      return false;
    }
    return true;
  }
}
