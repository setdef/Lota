// SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Reads a running app from outside, for ios_simulator.sh, which loads this
// library into a Simulator's app with DYLD_INSERT_LIBRARIES, so the app
// itself holds nothing for the check. It logs, under the app's identifier,
// the audio session's category each time it changes. A change counts once two readings in a row agree, since a
// reading taken while a category is being set can have the new category
// without its options.
@import AVFoundation;
@import Foundation;

#include <os/log.h>

static void watch(os_log_t log, dispatch_queue_t queue, NSString *what, NSString * (^read)(void)) {
  static NSMutableArray *timers;
  if (timers == nil) timers = [NSMutableArray new];
  dispatch_source_t timer = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, queue);
  dispatch_source_set_timer(timer, DISPATCH_TIME_NOW, NSEC_PER_SEC / 10, NSEC_PER_SEC / 100);
  __block NSString *last = nil;
  __block NSString *seen = nil;
  dispatch_source_set_event_handler(timer, ^{
    NSString *now = read();
    if ([now isEqualToString:seen] && ![now isEqualToString:last]) {
      last = now;
      os_log(log, "%{public}@: %{public}@", what, now);
    }
    seen = now;
  });
  dispatch_resume(timer);
  [timers addObject:timer];
}

__attribute__((constructor)) static void watch_app(void) {
  const char *identifier = NSBundle.mainBundle.bundleIdentifier.UTF8String;
  watch(os_log_create(identifier, "audio"), dispatch_get_global_queue(QOS_CLASS_UTILITY, 0),
        @"audio session", ^NSString * {
          AVAudioSession *session = AVAudioSession.sharedInstance;
          BOOL mixes = (session.categoryOptions & AVAudioSessionCategoryOptionMixWithOthers) != 0;
          return [NSString stringWithFormat:@"%@, mixWithOthers %@", session.category, mixes ? @"on" : @"off"];
        });
}
