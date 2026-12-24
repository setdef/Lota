// SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Reads the audio session of a running app, for ios_simulator.sh, which
// loads this library into a Simulator's app with DYLD_INSERT_LIBRARIES. It
// logs the session's category each time it changes, under the app's
// identifier, so the app itself holds nothing for the check. A change counts
// once two readings in a row agree, since a reading taken while a category
// is being set can have the new category without its options.
@import AVFoundation;
@import Foundation;

#include <os/log.h>

__attribute__((constructor)) static void watch_audio_session(void) {
  os_log_t log = os_log_create(NSBundle.mainBundle.bundleIdentifier.UTF8String, "audio");
  static dispatch_source_t timer;
  timer = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0,
                                 dispatch_get_global_queue(QOS_CLASS_UTILITY, 0));
  dispatch_source_set_timer(timer, DISPATCH_TIME_NOW, NSEC_PER_SEC / 10, NSEC_PER_SEC / 100);
  __block NSString *last = nil;
  __block NSString *seen = nil;
  dispatch_source_set_event_handler(timer, ^{
    AVAudioSession *session = AVAudioSession.sharedInstance;
    BOOL mixes = (session.categoryOptions & AVAudioSessionCategoryOptionMixWithOthers) != 0;
    NSString *now = [NSString stringWithFormat:@"%@, mixWithOthers %@", session.category, mixes ? @"on" : @"off"];
    if ([now isEqualToString:seen] && ![now isEqualToString:last]) {
      last = now;
      os_log(log, "audio session: %{public}@", now);
    }
    seen = now;
  });
  dispatch_resume(timer);
}
