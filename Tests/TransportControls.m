#import "AppController.h"

static void RunFor(NSTimeInterval seconds)
{
  [[NSRunLoop currentRunLoop] runUntilDate:
    [NSDate dateWithTimeIntervalSinceNow: seconds]];
}

int main(int argc, char **argv)
{
  NSAutoreleasePool *pool = [NSAutoreleasePool new];
  [NSApplication sharedApplication];
  // Standalone test binaries do not have the application's resource bundle.
  for (NSString *name in @[@"previous", @"play", @"pause", @"stop", @"next"])
    {
      NSString *imageName = [@"transport-" stringByAppendingString: name];
      NSImage *image = [[NSImage alloc] initWithContentsOfFile:
        [NSString stringWithFormat: @"Resources/%@.png", imageName]];
      [image setName: imageName];
    }
  NSCAssert(argc == 3, @"Expected two videos");
  NSCAssert([NSBundle loadNibFile: @"Resources/VideoPlayer.gorm"
    externalNameTable: @{NSNibOwner: NSApp} withZone: NSDefaultMallocZone()],
    @"Load edited Gorm interface");
  AppController *controller = [NSApp delegate];
  NSArray *paths = @[[NSString stringWithUTF8String: argv[1]],
                    [NSString stringWithUTF8String: argv[2]]];
  [controller setValue: [NSMutableArray arrayWithArray: paths] forKey: @"playedVideos"];
  NSMovieView *view = [controller valueForKey: @"movieView"];
  NSButton *play = [controller valueForKey: @"play"];
  NSButton *stop = [controller valueForKey: @"stop"];
  NSButton *previous = [controller valueForKey: @"previous"];
  NSButton *next = [controller valueForKey: @"next"];
  NSUInteger count = 0;
  for (NSView *child in [[play superview] subviews])
    if ([child isKindOfClass: [NSButton class]] && [child frame].size.height > 40)
      count++;
  NSCAssert(count == 4, @"Exactly four transport buttons in Gorm");
  for (NSButton *button in @[previous, play, stop, next])
    NSCAssert([button target] == controller && [button image] != nil,
      @"Connected button with an icon");
  [play performClick: nil];
  RunFor(0.3);
  NSCAssert([view isPlaying], @"Play starts first playlist item");
  NSCAssert([[play image] isEqual: [NSImage imageNamed: @"transport-pause"]], @"Pause icon");
  [play performClick: nil];
  double pausedPosition = [view currentPosition];
  RunFor(0.1);
  NSCAssert(![view isPlaying] && pausedPosition > 0, @"Pause preserves position");
  NSCAssert([[play image] isEqual: [NSImage imageNamed: @"transport-play"]], @"Play icon");
  [play performClick: nil];
  RunFor(0.1);
  NSCAssert([view isPlaying], @"Resume");
  [stop performClick: nil];
  RunFor(0.1);
  NSCAssert(![view isPlaying] && [view currentPosition] < 0.01, @"Stop rewinds and stays stopped");
  [next performClick: nil];
  NSCAssert([[[[view movie] URL] path] isEqual: paths[1]] && [view isPlaying], @"Next plays second item");
  [next performClick: nil];
  NSCAssert([[[[view movie] URL] path] isEqual: paths[1]], @"Next at last item stays there");
  [previous performClick: nil];
  NSCAssert([[[[view movie] URL] path] isEqual: paths[0]] && [view isPlaying], @"Previous plays first item");
  [previous performClick: nil];
  NSCAssert([[[[view movie] URL] path] isEqual: paths[0]], @"Previous at first item stays there");
  [stop performClick: nil];
  NSView *content = [[controller valueForKey: @"controlsPanel"] contentView];
  [content display];
  NSBitmapImageRep *rep = [content bitmapImageRepForCachingDisplayInRect: [content bounds]];
  [content cacheDisplayInRect: [content bounds] toBitmapImageRep: rep];
  [[rep representationUsingType: NSPNGFileType properties: @{}]
    writeToFile: @"/tmp/videoplayer-controls.png" atomically: YES];
  NSLog(@"Transport controls passed");
  [pool drain];
  return 0;
}
