// SPDX-License-Identifier: GPL-3.0-only
#import "LMDRespring.h"
#import "LMDControls.h"
#import <spawn.h>
#import <sys/wait.h>
#import <errno.h>

static NSDictionary *Running(void) {
    return [NSDictionary dictionaryWithContentsOfFile:[LMDStateDirectory stringByAppendingPathComponent:@"Running.plist"]];
}
static BOOL StatusChanged(NSDictionary *options, NSDictionary *running) {
    NSString *key = [options[@"modules"][@"statusBar"] boolValue] ? @"statusBar" : @"stockStatusBar";
    return ![options[@"modules"][@"statusBar"] isEqual:running[@"modules"][@"statusBar"]] ||
        ![options[key] isEqual:running[key]];
}
BOOL LMDNeedsRespring(NSDictionary *options) {
    NSDictionary *running = Running();
    if (!running) return YES;
    for (NSString *key in @[@"springboard",@"lockScreen"])
        if (![options[@"modules"][key] isEqual:running[@"modules"][key]]) return YES;
    return StatusChanged(options,running);
}
static BOOL Russian(void) { return [NSLocale.preferredLanguages.firstObject hasPrefix:@"ru"]; }
static void Restart(void) {
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT,0), ^{
        pid_t pid;
        char *args[] = {"killall","SpringBoard",NULL};
        int error = posix_spawn(&pid,"/usr/bin/killall",NULL,NULL,args,NULL);
        if (!error) {
            int status = 0;
            pid_t result;
            do { result = waitpid(pid,&status,0); } while (result == -1 && errno == EINTR);
            if (result == pid && WIFEXITED(status) && WEXITSTATUS(status) == 0) return;
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            NSString *message = Russian() ? @"Настройки сохранены. Не удалось перезапустить SpringBoard." : @"Settings saved. Could not restart SpringBoard.";
            [[[UIAlertView alloc] initWithTitle:@"LegacyMD" message:message delegate:nil cancelButtonTitle:@"OK" otherButtonTitles:nil] show];
        });
    });
}
static void OfferRestart(UIViewController *presenter, BOOL home) {
    if (!presenter || presenter.presentedViewController) return;
    BOOL ru = Russian();
    NSString *message = ru ? @"Настройки сохранены. Для применения изменений нужен перезапуск SpringBoard." :
        @"Your changes are saved. Restart SpringBoard to apply them.";
    if (home) message = ru ? @"Перезапустить SpringBoard, чтобы обновить иконки? Можно отложить перезапуск и продолжить настройку." :
        @"Restart to refresh the Home screen icons, or choose Later to keep customizing.";
    if (StatusChanged(LMDReadOptions(),Running()))
        message = [message stringByAppendingString:ru ? @" Для обновления статус-бара заново откройте приложения." :
            @" Reopen running apps to update their status bars."];
    LMDDialog *dialog = [LMDDialog dialogWithTitle:ru ? @"Перезапустить SpringBoard?" : @"Restart SpringBoard?"
        message:message confirmation:^{ Restart(); }];
    dialog.cancelTitle = ru ? @"Позже" : @"Later";
    dialog.confirmTitle = ru ? @"Перезапустить" : @"Respring";
    [presenter presentViewController:dialog animated:[LMDTheme duration:0.2]>0 completion:nil];
}

void LMDOfferRespring(UIViewController *presenter) { OfferRestart(presenter,NO); }
void LMDOfferHomeRespring(UIViewController *presenter) { OfferRestart(presenter,YES); }
