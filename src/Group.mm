#import <Cocoa/Cocoa.h>
#include <cstdlib>
#include <cstring>

// Resolve owns the menu and script lifecycle. Never manipulate AppKit from render.
// Keep this an optional shortcut. Workspace > Scripts remains the fallback.
static NSMenuItem *findItem(NSMenu *menu, NSString *title) {
    if (!menu) return nil;
    [menu update];
    for (NSMenuItem *it in menu.itemArray) {
        if ([it.title isEqualToString:title]) return it;
    }
    return nil;
}
static void openPanel(NSString *name) {
    const char* process=getprogname();
    if(!process || std::strcmp(process,"Resolve")!=0)return;
    dispatch_async(dispatch_get_main_queue(), ^{
        @autoreleasepool {
            @try {
                NSMenu *workspace=findItem(NSApp.mainMenu,@"Workspace").submenu;
                NSMenu *scripts=findItem(workspace,@"Scripts").submenu;
                NSMenuItem *entry=findItem(scripts,name);
                if (!entry || !entry.enabled || entry.submenu) return;
                NSInteger i=[scripts indexOfItem:entry];
                if (i>=0) [scripts performActionForItemAtIndex:i];
            } @catch (NSException *err) {
                NSLog(@"HeroMatch panel unavailable (%@)",err.name);
            }
        }
    });
}

void openGroupPanel(){openPanel(@"HeroMatch Live");}
void openScanPanel(int radius){
    if(radius==1)openPanel(@"HeroMatch Scan 3");
    else if(radius==2)openPanel(@"HeroMatch Scan");
}
