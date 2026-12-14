#import <Foundation/Foundation.h>
#define SDL_MAIN_HANDLED
#include <SDL.h>
#include <unistd.h>
#include <string>

const char *getDocumentsPath(void)
{
    static std::string documentsPath;
    @autoreleasepool {
        NSURL *documentsURL = [[[NSFileManager defaultManager]
            URLsForDirectory:NSDocumentDirectory
                   inDomains:NSUserDomainMask] firstObject];
        if (documentsURL != nil) {
            const char *path = [documentsURL fileSystemRepresentation];
            if (path != nullptr)
                documentsPath.assign(path);
        }
    }
    return documentsPath.c_str();
}

// Merge bundled payload into Documents without replacing saves, user settings,
// custom mods, or any file the user has already imported. Existing directories
// are traversed rather than skipped, so a partially populated "mods" folder is
// repaired on the next launch.
static void mergeBundledItem(NSURL *sourceURL, NSURL *destinationURL)
{
    NSFileManager *fileManager = [NSFileManager defaultManager];
    NSNumber *isDirectoryValue = nil;
    NSError *metadataError = nil;

    if (![sourceURL getResourceValue:&isDirectoryValue
                              forKey:NSURLIsDirectoryKey
                               error:&metadataError]) {
        NSLog(@"Could not inspect bundled item %@: %@", sourceURL.lastPathComponent, metadataError);
        return;
    }

    BOOL sourceIsDirectory = isDirectoryValue.boolValue;
    BOOL destinationIsDirectory = NO;
    BOOL destinationExists = [fileManager fileExistsAtPath:destinationURL.path
                                               isDirectory:&destinationIsDirectory];

    if (sourceIsDirectory) {
        if (destinationExists && !destinationIsDirectory) {
            NSLog(@"Preserving existing file instead of replacing it with directory: %@",
                  destinationURL.lastPathComponent);
            return;
        }

        if (!destinationExists) {
            NSError *createError = nil;
            if (![fileManager createDirectoryAtURL:destinationURL
                       withIntermediateDirectories:YES
                                        attributes:nil
                                             error:&createError]) {
                NSLog(@"Could not create Documents folder %@: %@",
                      destinationURL.lastPathComponent, createError);
                return;
            }
        }

        NSError *listError = nil;
        NSArray<NSURL *> *children = [fileManager
            contentsOfDirectoryAtURL:sourceURL
            includingPropertiesForKeys:@[NSURLIsDirectoryKey]
            options:0
            error:&listError];
        if (children == nil) {
            NSLog(@"Could not list bundled folder %@: %@",
                  sourceURL.lastPathComponent, listError);
            return;
        }

        for (NSURL *childURL in children) {
            NSURL *childDestinationURL = [destinationURL
                URLByAppendingPathComponent:childURL.lastPathComponent
                isDirectory:childURL.hasDirectoryPath];
            mergeBundledItem(childURL, childDestinationURL);
        }
        return;
    }

    // Preserve user files, but refresh the bundled base data pack if an
    // older or incomplete copy is already present in this app's Documents.
    if (destinationExists) {
        BOOL isBaseDataPack = [sourceURL.lastPathComponent isEqualToString:@"Data.rsdk"];
        if (!isBaseDataPack || destinationIsDirectory)
            return;

        if ([fileManager contentsEqualAtPath:sourceURL.path andPath:destinationURL.path])
            return;

        NSError *removeError = nil;
        if (![fileManager removeItemAtURL:destinationURL error:&removeError]) {
            NSLog(@"Could not replace outdated Data.rsdk in Documents: %@", removeError);
            return;
        }
        NSLog(@"Replacing outdated Documents/Data.rsdk with the bundled base data pack.");
    }

    NSError *copyError = nil;
    if (![fileManager copyItemAtURL:sourceURL toURL:destinationURL error:&copyError]) {
        NSLog(@"Could not import bundled file %@: %@",
              sourceURL.lastPathComponent, copyError);
    } else {
        NSLog(@"Imported bundled game file: %@", sourceURL.lastPathComponent);
    }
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
        includingPropertiesForKeys:@[NSURLIsDirectoryKey]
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
        mergeBundledItem(sourceURL, destinationURL);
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

        NSLog(@"Sonic 2 Absolute working directory: %@", documentsURL.path);
        copyBundledGameDataIfNeeded(documentsURL);

        if (chdir(documentsURL.fileSystemRepresentation) != 0) {
            NSLog(@"Could not switch to the app Documents directory.");
            return 1;
        }
    }

    return SDL_UIKitRunApp(argc, argv, SDL_main);
}
