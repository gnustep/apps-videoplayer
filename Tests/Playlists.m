#import "AppController.h"

static void RunFor(NSTimeInterval seconds)
{
  [[NSRunLoop currentRunLoop] runUntilDate:
    [NSDate dateWithTimeIntervalSinceNow: seconds]];
}

static void Click(NSView *content, NSString *title)
{
  for (NSView *view in [content subviews])
    if ([view isKindOfClass: [NSButton class]] && [[(NSButton *)view title] isEqual: title])
      {
        [(NSButton *)view performClick: nil];
        return;
      }
  NSCAssert(NO, @"Missing button %@", title);
}

int main(int argc, char **argv)
{
  NSAutoreleasePool *pool = [NSAutoreleasePool new];
  [NSApplication sharedApplication];
  NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
  NSString *first = [NSString stringWithUTF8String: argv[1]];
  NSString *second = [NSString stringWithUTF8String: argv[2]];
  NSArray *paths = @[first, second];
  [defaults setObject: paths forKey: @"PlayedVideos"];
  NSString *missing = [first stringByAppendingString: @".missing"];
  [defaults setObject: @{@"Saved": @[missing, first, first, @42], @"Bad": @1}
               forKey: @"Playlists"];
  NSCAssert([NSBundle loadNibFile: @"Resources/VideoPlayer.gorm"
    externalNameTable: @{NSNibOwner: NSApp} withZone: NSDefaultMallocZone()], @"Load interface");
  AppController *controller = [NSApp delegate];
  [controller applicationDidFinishLaunching: nil];
  NSMovieView *movie = [controller valueForKey: @"movieView"];
  NSTableView *library = [controller valueForKey: @"mediaTable"];
  NSOutlineView *outline = [controller valueForKey: @"playlistOutline"];
  NSPopUpButton *picker = [controller valueForKey: @"playlistPicker"];
  NSTextField *name = [controller valueForKey: @"playlistName"];
  NSView *content = [picker superview];
  NSTabView *tabs = [[[[controller valueForKey: @"mediaPanel"] contentView] subviews] firstObject];
  [library selectRowIndexes: [NSIndexSet indexSetWithIndexesInRange: NSMakeRange(0, 2)]
       byExtendingSelection: NO];
  [tabs selectTabViewItemAtIndex: 1];
  NSCAssert([outline numberOfRows] == 2 && [picker numberOfItems] == 2, @"Restore library and lists");
  [picker selectItemWithTitle: @"Saved"];
  [picker sendAction: [picker action] to: [picker target]];
  NSCAssert([outline numberOfRows] == 2 && [movie movie] == nil, @"Sanitize without autoplay");
  [name setStringValue: @"New list"];
  Click(content, @"New");
  NSCAssert([outline numberOfRows] == 0, @"Empty new playlist");
  Click(content, @"Add Selected");
  Click(content, @"Add Selected");
  NSCAssert([outline numberOfRows] == 2, @"Add library selection once");
  Click(content, @"Down");
  NSCAssert([[outline itemAtRow: 0] isEqual: second], @"Move down");
  Click(content, @"Up");
  NSCAssert([[outline itemAtRow: 0] isEqual: first], @"Move up");
  Click(content, @"Remove");
  NSCAssert([outline numberOfRows] == 1 && [library numberOfRows] == 2, @"Removal is local");
  Click(content, @"Add Selected");
  [name setStringValue: @"Renamed"];
  Click(content, @"Rename");
  NSDictionary *saved = [defaults dictionaryForKey: @"Playlists"];
  NSArray *expected = @[second, first];
  NSCAssert([saved[@"Renamed"] isEqual: expected] && !saved[@"New list"], @"Save order and name");
  NSCAssert(![movie movie], @"Editing never starts playback");
  Click(content, @"Play");
  NSCAssert([[[[movie movie] URL] path] isEqual: second], @"Play named list in its own order");
  [picker selectItemWithTitle: @"Saved"];
  [picker sendAction: [picker action] to: [picker target]];
  [controller nextVideo: nil];
  NSCAssert([[[[movie movie] URL] path] isEqual: first], @"Next follows named list");
  [controller previousVideo: nil];
  NSCAssert([[[[movie movie] URL] path] isEqual: second] && [outline selectedRow] == -1,
    @"Browsing a different playlist leaves the playing list active");
  RunFor(0.3);
  [controller togglePlayback: nil];
  RunFor(0.7);
  NSCAssert(![movie isPlaying] && [[[[movie movie] URL] path] isEqual: second], @"Pause stays paused");
  [controller togglePlayback: nil];
  RunFor(4.4);
  NSCAssert([[[[movie movie] URL] path] isEqual: first] && [movie isPlaying], @"Advance at end");
  RunFor(4.4);
  NSCAssert(![movie isPlaying] && [[[[movie movie] URL] path] isEqual: first], @"Stop at end");
  Click(content, @"Play");
  NSCAssert([movie isPlaying] && [outline selectedRow] == 1
    && [[[[movie movie] URL] path] isEqual: first], @"Skip missing files");
  [[controller valueForKey: @"window"] performClose: nil];
  NSCAssert(![controller valueForKey: @"playingPlaylist"], @"Close ends the playlist");
  NSLog(@"Playlist tests passed");
  [pool drain];
  return 0;
}
