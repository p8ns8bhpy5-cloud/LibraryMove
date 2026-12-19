#import "AxsLibraryMoveLog.h"
#import <time.h>

static NSString *const kAxsLibraryMoveLogPath = @"/var/mobile/Library/AxsLibraryMove.log";
static dispatch_queue_t axs_librarymove_logQueue(void) {
    static dispatch_queue_t q;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        q = dispatch_queue_create("com.axs.librarymove.log", DISPATCH_QUEUE_SERIAL);
    });
    return q;
}

void axs_librarymove_resetLog(void) {
    dispatch_async(axs_librarymove_logQueue(), ^{
        NSFileManager *fm = [NSFileManager defaultManager];
        NSString *dir = [kAxsLibraryMoveLogPath stringByDeletingLastPathComponent];
        if (![fm fileExistsAtPath:dir]) {
            [fm createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:NULL];
        }
        FILE *f = fopen([kAxsLibraryMoveLogPath UTF8String], "w");
        if (f) fclose(f);
    });
}

static void axs_librarymove_writeLine(NSString *line) {
    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *dir = [kAxsLibraryMoveLogPath stringByDeletingLastPathComponent];
    if (![fm fileExistsAtPath:dir]) {
        [fm createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:NULL];
    }
    FILE *f = fopen([kAxsLibraryMoveLogPath UTF8String], "a");
    if (f) {
        fprintf(f, "%s\n", [line UTF8String]);
        fclose(f);
    }
}

void axs_librarymove_logSeparator(NSString *title) {
    dispatch_async(axs_librarymove_logQueue(), ^{
        time_t now = time(NULL);
        struct tm tmv;
        localtime_r(&now, &tmv);
        char stamp[32];
        strftime(stamp, sizeof(stamp), "%Y-%m-%d %H:%M:%S", &tmv);
        axs_librarymove_writeLine([NSString stringWithFormat:@"\n===== [%s] %@ =====", stamp, title]);
    });
}

void axs_librarymove_log(NSString *format, ...) {
    if (!format) return;
    va_list args;
    va_start(args, format);
    NSString *msg = [[NSString alloc] initWithFormat:format arguments:args];
    va_end(args);
    dispatch_async(axs_librarymove_logQueue(), ^{
        axs_librarymove_writeLine(msg);
    });
}
