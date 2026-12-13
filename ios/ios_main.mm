#import <Foundation/Foundation.h>
#define SDL_MAIN_HANDLED
#include <SDL.h>
#include <unistd.h>
#include <string>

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

static void copyBundledGameDataIfNeeded(NSURL *documentsURL)
{
    NSFileManager *fileManager = [NSFileManager defaultManager];
    NSURL *bundleGameDataURL = [[[NSBundle mainBundle] resourceURL]
        URLByAppendingPathComponent:@"GameData" isDirectory:YES];

    BOOL isDirectory = NO;
    if (![fileManager fileExistsAtPath:bundleGameDataURL.path isDirectory:&isDirectory] ||
        !isDirectory) {
        NSLog(@"No bundled GameData folder; expecting game files in Documents.");
        return;
    }

    NSError *listError = nil;
    NSArray<NSURL *> *items = [fileManager
        contentsOfDirectoryAtURL:bundleGameDataURL
        includingPropertiesForKeys:nil
        options:0
        error:&listError];

    if (items == nil) {
        NSLog(@"Could not list bundled GameData: %@", listError);
        return;
    }

    for (NSURL *sourceURL in items) {
        NSURL *destinationURL = [documentsURL
            URLByAppendingPathComponent:sourceURL.lastPathComponent
            isDirectory:sourceURL.hasDirectoryPath];

        // Never overwrite saves, settings, or files the user has already imported.
        if ([fileManager fileExistsAtPath:destinationURL.path])
            continue;

        NSError *copyError = nil;
        if (![fileManager copyItemAtURL:sourceURL toURL:destinationURL error:&copyError]) {
            NSLog(@"Could not import %@ into Documents: %@",
                  sourceURL.lastPathComponent, copyError);
        } else {
            NSLog(@"Imported bundled game content: %@", sourceURL.lastPathComponent);
        }
    }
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

        copyBundledGameDataIfNeeded(documentsURL);

        if (chdir(documentsURL.fileSystemRepresentation) != 0) {
            NSLog(@"Could not switch to the app Documents directory.");
            return 1;
        }
    }

    return SDL_UIKitRunApp(argc, argv, SDL_main);
}
