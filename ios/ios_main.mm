#import <Foundation/Foundation.h>
#define SDL_MAIN_HANDLED
#include <SDL.h>
#include <unistd.h>
#include <string>

extern int SDL_main(int argc, char *argv[]);

// RSDKv4 stores user saves in the app's writable Documents directory.
const char *getDocumentsPath(void)
{
    static std::string documentsPath;
    @autoreleasepool {
        NSURL *documentsURL = [[[NSFileManager defaultManager]
            URLsForDirectory:NSDocumentDirectory
                   inDomains:NSUserDomainMask] firstObject];
        if (documentsURL != nil) {
            const char *path = [documentsURL fileSystemRepresentation];
            if (path != nullptr) {
                documentsPath.assign(path);
            }
        }
    }
    return documentsPath.c_str();
}

int main(int argc, char *argv[])
{
    @autoreleasepool {
        NSFileManager *fileManager = [NSFileManager defaultManager];
        NSURL *documentsURL = [[fileManager URLsForDirectory:NSDocumentDirectory
                                                   inDomains:NSUserDomainMask] firstObject];

        NSError *error = nil;
        if (documentsURL == nil ||
            ![fileManager createDirectoryAtURL:documentsURL
                   withIntermediateDirectories:YES
                                    attributes:nil
                                         error:&error]) {
            NSLog(@"Could not prepare Documents directory: %@", error);
            return 1;
        }

        if (chdir(documentsURL.fileSystemRepresentation) != 0) {
            NSLog(@"Could not switch to the app Documents directory.");
            return 1;
        }
    }

    return SDL_UIKitRunApp(argc, argv, SDL_main);
}
