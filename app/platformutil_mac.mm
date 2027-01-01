// SPDX-FileCopyrightText: 2027 Gary Wang <git@blumia.net>
//
// SPDX-License-Identifier: MIT

#import <AppKit/AppKit.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>

#include "platformutil.h"

#include <QCoreApplication>
#include <QDebug>
#include <QEventLoop>
#include <QFileInfo>
#include <QWidget>

#include <dispatch/dispatch.h>

// Finder's "Open With > Other..." dialog is an ordinary open panel limited to applications,
// with everything but the recommended applications disabled until the user asks for all of
// them. This delegate keeps such a panel informed about the recommended applications.
@interface PPICOpenWithPanelDelegate : NSObject <NSOpenSavePanelDelegate>
@property (nonatomic, weak) NSOpenPanel *panel;
@property (nonatomic, assign) BOOL showAllApplications;
@property (nonatomic, strong) NSSet<NSString *> *recommendedPaths;
@property (nonatomic, strong) NSSet<NSString *> *recommendedBundleIdentifiers;
- (instancetype)initWithRecommendedApplications:(NSArray<NSURL *> *)appURLs;
- (void)scopeChanged:(NSPopUpButton *)sender;
@end

@implementation PPICOpenWithPanelDelegate

- (instancetype)initWithRecommendedApplications:(NSArray<NSURL *> *)appURLs
{
    self = [super init];
    if (self) {
        NSString *ownBundleIdentifier = NSBundle.mainBundle.bundleIdentifier;
        NSMutableSet<NSString *> *paths = [NSMutableSet set];
        NSMutableSet<NSString *> *bundleIdentifiers = [NSMutableSet set];
        for (NSURL *appURL in appURLs) {
            NSBundle *bundle = [NSBundle bundleWithURL:appURL];
            // Opening the image again with this very application is pointless.
            if (ownBundleIdentifier.length && [bundle.bundleIdentifier isEqualToString:ownBundleIdentifier]) continue;
            if (appURL.path) [paths addObject:appURL.path.stringByStandardizingPath];
            if (bundle.bundleIdentifier) [bundleIdentifiers addObject:bundle.bundleIdentifier];
        }
        _recommendedPaths = paths;
        _recommendedBundleIdentifiers = bundleIdentifiers;
    }
    return self;
}

- (BOOL)panel:(id)sender shouldEnableURL:(NSURL *)url
{
    // The allowed content types already limit the choice to applications.
    if (self.showAllApplications) return YES;

    // Launch Services may report an application at another location than the panel shows
    // it at (Safari lives in a cryptex, for example), so also compare bundle identifiers.
    NSString *path = url.path.stringByStandardizingPath;
    if (path && [self.recommendedPaths containsObject:path]) return YES;
    NSString *bundleIdentifier = [NSBundle bundleWithURL:url].bundleIdentifier;
    return bundleIdentifier ? [self.recommendedBundleIdentifiers containsObject:bundleIdentifier] : NO;
}

- (void)scopeChanged:(NSPopUpButton *)sender
{
    self.showAllApplications = (sender.indexOfSelectedItem == 1);
    if (@available(macOS 12.0, *)) {
        // Re-assigning equivalent allowed types is the one public way to make a running
        // panel ask its delegate again which items to enable.
        self.panel.allowedContentTypes = self.showAllApplications
            ? @[ UTTypeApplication, UTTypeApplicationBundle ] // a subtype, so this still only admits applications
            : @[ UTTypeApplication ];
    }
}

@end

namespace PlatformUtil
{

bool isOpenWithSupported()
{
    // The chooser is built from -[NSWorkspace URLsForApplicationsToOpenURL:] and UTType.
    if (@available(macOS 12.0, *)) return true;
    return false;
}

OpenWithResult openWith(QWidget *parent, const QUrl &localFileUrl)
{
    if (!localFileUrl.isLocalFile()) return OpenWithResult::Failed;
    if (!@available(macOS 12.0, *)) return OpenWithResult::NotSupported;

    const QFileInfo fileInfo(localFileUrl.toLocalFile());
    if (!fileInfo.isFile()) return OpenWithResult::Failed;

    NSWorkspace *workspace = NSWorkspace.sharedWorkspace;
    NSURL *fileURL = [NSURL fileURLWithPath:QString(fileInfo.absoluteFilePath()).toNSString()];
    NSURL *defaultAppURL = [workspace URLForApplicationToOpenURL:fileURL];
    NSMutableArray<NSURL *> *appURLs = [[workspace URLsForApplicationsToOpenURL:fileURL] mutableCopy];
    if (defaultAppURL && ![appURLs containsObject:defaultAppURL]) [appURLs addObject:defaultAppURL];

    PPICOpenWithPanelDelegate *delegate = [[PPICOpenWithPanelDelegate alloc] initWithRecommendedApplications:appURLs];

    NSPopUpButton *scopePopup = [[NSPopUpButton alloc] initWithFrame:NSMakeRect(0, 0, 260, 25) pullsDown:NO];
    [scopePopup addItemsWithTitles:@[
        QCoreApplication::translate("PlatformUtil", "Recommended Applications").toNSString(),
        QCoreApplication::translate("PlatformUtil", "All Applications").toNSString(),
    ]];
    scopePopup.target = delegate;
    scopePopup.action = @selector(scopeChanged:);
    NSView *accessoryView = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 400, 36)];
    scopePopup.frame = NSMakeRect(NSMidX(accessoryView.frame) - NSWidth(scopePopup.frame) / 2, 6,
                                  NSWidth(scopePopup.frame), NSHeight(scopePopup.frame));
    [accessoryView addSubview:scopePopup];

    NSOpenPanel *panel = NSOpenPanel.openPanel;
    panel.allowedContentTypes = @[ UTTypeApplication ];
    panel.directoryURL = [NSURL fileURLWithPath:@"/Applications"];
    panel.canChooseFiles = YES;
    panel.canChooseDirectories = NO;
    panel.allowsMultipleSelection = NO;
    panel.title = QCoreApplication::translate("PlatformUtil", "Open With").toNSString();
    panel.message = QCoreApplication::translate("PlatformUtil", "Choose an application to open the document “%1”.")
                        .arg(fileInfo.fileName())
                        .toNSString();
    panel.accessoryView = accessoryView;
    panel.delegate = delegate;
    delegate.panel = panel;

    // Present the panel as a sheet of the parent window, like Finder does, and keep a Qt event
    // loop running until it is dismissed. -[NSOpenPanel runModal] is not an option here: a
    // QMenu hides itself and interrupts its exec loop right before the slot is called, and
    // that pending interrupt also ends the NSApplication modal loop at the first spin.
    NSWindow *window = parent ? [(__bridge NSView *)(void *)parent->window()->winId() window] : nil;
    QEventLoop loop;
    QEventLoop *loopPointer = &loop;
    __block NSModalResponse response = NSModalResponseCancel;
    void (^dismissed)(NSModalResponse) = ^(NSModalResponse result) {
        response = result;
        loopPointer->quit();
    };
    if (window) {
        [panel beginSheetModalForWindow:window completionHandler:dismissed];
    } else {
        [panel beginWithCompletionHandler:dismissed];
    }
    loop.exec();
    if (response != NSModalResponseOK) return OpenWithResult::Cancelled;

    NSURL *appURL = panel.URLs.firstObject;
    if (!appURL) return OpenWithResult::Failed;

    NSWorkspaceOpenConfiguration *configuration = [[NSWorkspaceOpenConfiguration alloc] init];
    configuration.createsNewApplicationInstance = NO;
    dispatch_semaphore_t launched = dispatch_semaphore_create(0);
    __block NSError *launchError = nil;
    [workspace openURLs:@[ fileURL ]
        withApplicationAtURL:appURL
                configuration:configuration
            completionHandler:^(NSRunningApplication *app, NSError *error) {
                launchError = error;
                dispatch_semaphore_signal(launched);
            }];
    // The completion handler is called on a concurrent queue, so waiting here can't deadlock;
    // the timeout only keeps the UI from freezing should something go wrong.
    if (dispatch_semaphore_wait(launched, dispatch_time(DISPATCH_TIME_NOW, 5 * NSEC_PER_SEC)) != 0) {
        return OpenWithResult::Ok;
    }
    if (launchError) {
        qWarning() << "Failed to open" << localFileUrl << "with" << QString::fromNSString(launchError.localizedDescription);
        return OpenWithResult::Failed;
    }
    return OpenWithResult::Ok;
}

void showInFileManager(const QUrl &localFileUrl)
{
    if (!localFileUrl.isLocalFile()) return;

    const QFileInfo fileInfo(localFileUrl.toLocalFile());
    if (!fileInfo.exists()) return;

    NSURL *fileURL = [NSURL fileURLWithPath:QString(fileInfo.absoluteFilePath()).toNSString()];
    [NSWorkspace.sharedWorkspace activateFileViewerSelectingURLs:@[ fileURL ]];
}

} // namespace PlatformUtil
