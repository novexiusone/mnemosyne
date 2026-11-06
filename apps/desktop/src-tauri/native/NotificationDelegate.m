#import <AppKit/AppKit.h>
#import <UserNotifications/UserNotifications.h>

@interface MnemosyneNotificationDelegate : NSObject <UNUserNotificationCenterDelegate>
@end

@implementation MnemosyneNotificationDelegate

- (void)userNotificationCenter:(UNUserNotificationCenter *)center
    didReceiveNotificationResponse:(UNNotificationResponse *)response
             withCompletionHandler:(void (^)(void))completionHandler {
    NSString *deepLink = response.notification.request.content.userInfo[@"deepLink"];
    if ([deepLink isEqualToString:@"mnemosyne://review"]) {
        NSURL *url = [NSURL URLWithString:deepLink];
        if (url != nil) {
            [[NSWorkspace sharedWorkspace] openURL:url];
        }
    }
    completionHandler();
}

@end

void mnemosyne_install_notification_delegate(void) {
    static MnemosyneNotificationDelegate *delegate = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        delegate = [[MnemosyneNotificationDelegate alloc] init];
        [UNUserNotificationCenter currentNotificationCenter].delegate = delegate;
    });
}
