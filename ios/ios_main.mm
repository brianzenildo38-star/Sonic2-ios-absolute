#import <Foundation/Foundation.h>
#define SDL_MAIN_HANDLED
#include <SDL.h>
#include <unistd.h>
#include <string>

static std::string gDocumentsPath;

const char *getDocumentsPath(void)
{
    @autoreleasepool {
        NSFileManager *fileManager = [NSFileManager defaultManager];
        NSURL *documentsURL = [[fileManager URLsForDirectory:NSDocumentDirectory
                                                   inDomains:NSUserDomainMask] firstObject];
        if (!documentsURL)
            return "";

        const char *path = documentsURL.fileSystemRepresentation;
        if (path)
            gDocumentsPath.assign(path);
    }

    return gDocumentsPath.c_str();
}

int main(int argc, char *argv[])
{
    @autoreleasepool {
        NSFileManager *fileManager = [NSFileManager defaultManager];
        NSURL *documentsURL = [[fileManager URLsForDirectory:NSDocumentDirectory
                                                    inDomains:NSUserDomainMask] firstObject];

        NSError *error = nil;
        if (![fileManager createDirectoryAtURL:documentsURL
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
