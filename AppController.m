/* 
   Project: VideoPlayer

   Author: Gregory John Casamento,,,

   Created: 2025-06-03 03:09:42 -0400 by heron
   
   Application Controller
*/

#import "AppController.h"

#import <math.h>

static NSString *PlaylistsDefaultsKey = @"Playlists";
static NSString *PlayedVideosDefaultsKey = @"PlayedVideos";

@interface NSMovieView (VideoPlayerDuration)
- (int64_t) getDuration;
- (BOOL) seekToTime: (int64_t)timestamp;
- (void) displayCurrentFrame;
@end

// Optional GNUstep playback backend extensions.
@interface NSMovieView (VideoPlayerSubtitles)
- (NSArray *) subtitleStreams;
- (int) subtitleStreamIndex;
- (BOOL) setSubtitleStreamIndex: (int)index;
@end

@interface AppController (Private)
- (void) createSubtitleControls;
- (void) updateSubtitleControls;
- (BOOL) supportsSubtitles;
- (BOOL) playVideoAtPath: (NSString *)filename sender: (id)sender;
- (BOOL) openVideoDocumentAtPath: (NSString *)filename;
- (BOOL) addPlayedVideoIfNeeded: (NSString *)filename;
- (void) savePlayedVideos;
- (void) reloadPlaylistViews;
- (void) setupPlaylists;
- (void) changePlaylist: (id)sender;
- (BOOL) playList: (NSArray *)list fromIndex: (NSInteger)index
             step: (NSInteger)step sender: (id)sender;
- (void) attachControlsPanel;
- (void) reconnectMovieControls;
- (void) updatePlaybackControls;
- (void) playAdjacentVideo: (NSInteger)offset sender: (id)sender;
- (void) startTimeTimer;
- (void) stopTimeTimer;
- (void) updateTimeLeft: (NSTimer *)timer;
- (void) cacheLengthForCurrentVideoAtPath: (NSString *)filename;
- (int64_t) durationForCurrentVideo;
- (void) updateMovieWindowAspectRatio;
- (NSString *) lengthStringForVideoAtPath: (NSString *)filename;
- (NSString *) displayValueForVideoAtPath: (NSString *)filename
                             columnIdentifier: (id)identifier;
- (NSString *) stringFromDuration: (int64_t)duration;
@end

@implementation AppController

+ (void) initialize
{
  NSMutableDictionary *defaults = [NSMutableDictionary dictionary];

  /*
   * Register your app's defaults here by adding objects to the
   * dictionary, eg
   *
   * [defaults setObject:anObject forKey:keyForThatObject];
   *
   */
  [defaults setObject: [NSArray array] forKey: PlayedVideosDefaultsKey];
  
  [[NSUserDefaults standardUserDefaults] registerDefaults: defaults];
  [[NSUserDefaults standardUserDefaults] synchronize];
}

- (void) awakeFromNib
{
  NSArray *playedVideos =
    [[NSUserDefaults standardUserDefaults] arrayForKey: PlayedVideosDefaultsKey];
  NSEnumerator *enumerator = [playedVideos objectEnumerator];
  id object = nil;

  [_volume setFloatValue: 1.0];
  [_info setStringValue: @""];
  [_time setStringValue: @""];
  [_timeSlider setMinValue: 0.0];
  [_timeSlider setMaxValue: 1.0];
  [_timeSlider setDoubleValue: 0.0];
  [_timeSlider setTarget: self];
  [_timeSlider setAction: @selector(time:)];
  [_timeSlider setContinuous: NO];
  [self reconnectMovieControls];
  [self createSubtitleControls];
  [self updateSubtitleControls];

  _playedVideos = [[NSMutableArray alloc] init];
  _videoLengths = [[NSMutableDictionary alloc] init];
  while ((object = [enumerator nextObject]) != nil)
    {
      if ([object isKindOfClass: [NSString class]])
        {
          [self addPlayedVideoIfNeeded: object];
        }
    }
  
  [_mediaTable setDelegate: self];
  [_mediaTable setDataSource: self];
  
  [_playlistOutline setDataSource: self];
  [self setupPlaylists];

  [self updatePlaybackControls];

  [_volumeLevel setStringValue: @"100%%"]; // set to 100%. Might get this from defaults later.
  
  // The same window and movie view are reused when another video is opened.
  [_window setReleasedWhenClosed: NO];
  [_window setDelegate: self];
  //  [self attachControlsPanel];
}

- (void) dealloc
{
  [self stopTimeTimer];
  RELEASE(_playingPlaylist);
  RELEASE(_playlists);
  RELEASE(_namedPlaylistButtons);
  RELEASE(_playedVideos);
  RELEASE(_videoLengths);
  RELEASE(_subtitleStreams);
  [super dealloc];
}

- (void) applicationDidFinishLaunching: (NSNotification *)aNotif
{
  NSImage *icon = [NSImage imageNamed: @"videoplayer.png"];

  // Uncomment if your application is Renaissance-based
  //  [NSBundle loadGSMarkupNamed: @"Main" owner: self];
  if (icon != nil)
    {
      [NSApp setApplicationIconImage: icon];
    }
}

- (void) applicationWillTerminate: (NSNotification *)aNotif
{
}

- (BOOL) application: (NSApplication *)application
	    openFile: (NSString *)fileName
{
  return [self openVideoDocumentAtPath: fileName];
}

- (IBAction) showPrefPanel: (id)sender
{
}

- (IBAction) openFile: (id)sender
{
  NSOpenPanel *op = [NSOpenPanel openPanel];
  NSModalResponse response; 

  [op setAllowedFileTypes: [NSMovie movieUnfilteredFileTypes]];
  response = [op runModal];
  if (response == NSModalResponseOK)
    {
      NSString *filename = [op filename];

      if (filename != nil)
        {
          [self openVideoDocumentAtPath: filename];
        }
    }
}

- (IBAction) volume: (id)sender
{
  CGFloat level = [sender floatValue];
  NSUInteger vol = (NSUInteger)(level * 100.0);
  NSString *value = [NSString stringWithFormat: @"%lu%%", vol];

  // Set volume and the value of the volume display...
  [_movieView setVolume: level];
  [_volumeLevel setStringValue: value];
}

- (IBAction) mute: (id)sender
{
  [_movieView setMuted: [sender state] == NSOnState ? YES : NO];
}

- (BOOL) supportsSubtitles
{
  return [_movieView respondsToSelector: @selector(subtitleStreams)]
    && [_movieView respondsToSelector: @selector(subtitleStreamIndex)]
    && [_movieView respondsToSelector: @selector(setSubtitleStreamIndex:)];
}

- (void) createSubtitleControls
{
  NSView *content = [_controlsPanel contentView];
  NSArray *views = [[content subviews] copy];
  NSSize size = [content frame].size;
  NSView *view;

  // Make room below the controls authored in Gorm, keeping their layout intact.
  [content setAutoresizesSubviews: NO];
  [_controlsPanel setContentSize: NSMakeSize(size.width, size.height + 40)];
  for (view in views)
    {
      NSPoint origin = [view frame].origin;
      origin.y += 40;
      [view setFrameOrigin: origin];
    }
  RELEASE(views);
  [content setAutoresizesSubviews: YES];

  _subtitles = [[NSButton alloc] initWithFrame: NSMakeRect(12, 10, 100, 24)];
  [_subtitles setButtonType: NSSwitchButton];
  [_subtitles setTitle: _(@"Subtitles")];
  [_subtitles setTarget: self];
  [_subtitles setAction: @selector(toggleSubtitles:)];
  [content addSubview: _subtitles];
  RELEASE(_subtitles);

  _subtitleStream = [[NSPopUpButton alloc]
    initWithFrame: NSMakeRect(120, 10, size.width - 132, 24) pullsDown: NO];
  [_subtitleStream setAutoresizingMask: NSViewWidthSizable];
  [_subtitleStream setTarget: self];
  [_subtitleStream setAction: @selector(selectSubtitleStream:)];
  [_subtitleStream setToolTip: _(@"Subtitle stream")];
  [content addSubview: _subtitleStream];
  RELEASE(_subtitleStream);
}

- (void) updateSubtitleControls
{
  BOOL supported = [self supportsSubtitles];
  NSArray *streams = supported ? [_movieView subtitleStreams] : nil;
  int current = supported && [streams count] > 0
    ? [_movieView subtitleStreamIndex] : -1;

  if (streams == nil)
    streams = [NSArray array];

  if (_subtitleStreams == nil || ![_subtitleStreams isEqual: streams])
    {
      NSDictionary *stream;
      ASSIGN(_subtitleStreams, streams);
      [_subtitleStream removeAllItems];
      for (stream in _subtitleStreams)
        {
          int index = [[stream objectForKey: @"index"] intValue];
          NSString *title = [stream objectForKey: @"title"];
          NSString *language = [stream objectForKey: @"language"];
          NSString *label = [NSString stringWithFormat: _(@"Stream %d"), index];
          if ([title length] > 0)
            label = [label stringByAppendingFormat: @" — %@", title];
          if ([language length] > 0)
            label = [label stringByAppendingFormat: @" (%@)", language];
          [_subtitleStream addItemWithTitle: label];
          [[_subtitleStream lastItem] setTag: index];
        }
      if ([_subtitleStreams count] == 0)
        [_subtitleStream addItemWithTitle: _(@"No subtitles available")];
    }

  if (current >= 0)
    [_subtitleStream selectItemWithTag: current];
  [_subtitles setState: current >= 0 ? NSOnState : NSOffState];
  [_subtitles setEnabled: [_subtitleStreams count] > 0];
  [_subtitleStream setEnabled: [_subtitleStreams count] > 0];
}

- (IBAction) toggleSubtitles: (id)sender
{
  if ([self supportsSubtitles] && [_subtitleStreams count] > 0)
    {
      int index = [_subtitles state] == NSOnState
        ? (int)[[_subtitleStream selectedItem] tag] : -1;
      if (![_movieView setSubtitleStreamIndex: index])
        NSBeep();
    }
  [self updateSubtitleControls];
}

- (IBAction) selectSubtitleStream: (id)sender
{
  // Choosing a stream also turns subtitles on.
  if ([self supportsSubtitles] && [_subtitleStreams count] > 0)
    {
      if (![_movieView setSubtitleStreamIndex:
                           (int)[[_subtitleStream selectedItem] tag]])
        NSBeep();
    }
  [self updateSubtitleControls];
}

- (IBAction) time: (id)sender
{
  int64_t duration = [self durationForCurrentVideo];
  double position = [_timeSlider doubleValue];
  int64_t timestamp = 0;
  BOOL wasPlaying = [_movieView isPlaying];
  BOOL didSeek = NO;

  if (_seekingWithTimeSlider)
    {
      return;
    }

  if (duration <= 0 || [_movieView movie] == nil)
    {
      [_timeSlider setDoubleValue: 0.0];
      [self updateTimeLeft: nil];
      return;
    }

  if (position < 0.0)
    {
      position = 0.0;
    }
  else if (position > 1.0)
    {
      position = 1.0;
    }

  timestamp = (int64_t)((double)duration * position);
  _seekingWithTimeSlider = YES;
  [NSObject cancelPreviousPerformRequestsWithTarget: _movieView];
  if ([_movieView respondsToSelector: @selector(seekToTime:)])
    {
      didSeek = [_movieView seekToTime: timestamp];
      if (didSeek)
        {
          if ([_movieView respondsToSelector: @selector(displayCurrentFrame)])
            {
              [_movieView displayCurrentFrame];
            }
          if (wasPlaying)
            {
              [_movieView performSelector: @selector(start:)
                               withObject: sender
                               afterDelay: 0.1];
            }
        }
    }
  _seekingWithTimeSlider = NO;

  [self updateTimeLeft: nil];
}

// Data Source (TableView)

- (NSInteger) numberOfRowsInTableView: (NSTableView *)tv
{
  return [_playedVideos count];
}

- (id)           tableView: (NSTableView *)tv
 objectValueForTableColumn: (NSTableColumn *)tc
		       row: (NSInteger)row
{
  if (row >= 0 && row < [_playedVideos count])
    {
      if ([[tc identifier] isEqualToString: @"column1"])
        {
          NSString *fullPath = [_playedVideos objectAtIndex: row];
          return [self displayValueForVideoAtPath: fullPath
                                 columnIdentifier: [tc identifier]];
        }
      else if ([[tc identifier] isEqualToString: @"column2"])
        {
          NSString *fullPath = [_playedVideos objectAtIndex: row];
          return [self displayValueForVideoAtPath: fullPath
                                 columnIdentifier: [tc identifier]];
        }
    }
  return nil;
}

// The library remains the default list. Named lists own their ordering.
- (NSMutableArray *) selectedPlaylist
{
  if ([_playlistPicker indexOfSelectedItem] <= 0)
    return _playedVideos;
  return [_playlists objectForKey: [_playlistPicker titleOfSelectedItem]];
}

- (void) selectPlaylist: (NSString *)name
{
  [_playlistPicker removeAllItems];
  [_playlistPicker addItemWithTitle: _(@"All Videos")];
  [_playlistPicker addItemsWithTitles:
    [[_playlists allKeys] sortedArrayUsingSelector: @selector(caseInsensitiveCompare:)]];
  if (name != nil)
    [_playlistPicker selectItemWithTitle: name];
  else
    [_playlistPicker selectItemAtIndex: 0];
  [self changePlaylist: nil];
}

- (void) changePlaylist: (id)sender
{
  BOOL named = [_playlistPicker indexOfSelectedItem] > 0;
  for (NSButton *button in _namedPlaylistButtons)
    [button setEnabled: named];
  [_playlistName setStringValue: named ? [_playlistPicker titleOfSelectedItem] : @""];
  [_playlistOutline deselectAll: self];
  [self reloadPlaylistViews];
}

- (void) setupPlaylists
{
  NSDictionary *saved = [[NSUserDefaults standardUserDefaults]
    dictionaryForKey: PlaylistsDefaultsKey];
  _playlists = [NSMutableDictionary new];
  for (id name in saved)
    {
      id entries = [saved objectForKey: name];
      if (![name isKindOfClass: [NSString class]] || ![name length]
          || [name isEqual: _(@"All Videos")] || ![entries isKindOfClass: [NSArray class]])
        continue;
      NSMutableArray *paths = [NSMutableArray array];
      for (id path in entries)
        if ([path isKindOfClass: [NSString class]] && [path length]
            && ![paths containsObject: path])
          [paths addObject: path];
      [_playlists setObject: paths forKey: name];
    }

  NSScrollView *scroll = [_playlistOutline enclosingScrollView];
  NSView *content = [scroll superview];
  NSRect frame = [scroll frame];
  CGFloat x = NSMinX(frame);
  CGFloat top = NSMaxY(frame) - 28;
  CGFloat bottom = NSMinY(frame);
  frame.origin.y += 36;
  frame.size.height -= 72;
  [scroll setFrame: frame];
  NSTableColumn *column = [[_playlistOutline tableColumns] objectAtIndex: 0];
  [column setMaxWidth: 10000];
  [column setWidth: [scroll contentSize].width];
  [column setEditable: NO];
  [_playlistOutline setOutlineTableColumn: column];
  [_playlistOutline setAllowsEmptySelection: YES];
  [_playlistOutline setAllowsMultipleSelection: NO];
  [_playlistOutline setTarget: self];
  [_playlistOutline setDoubleAction: @selector(playPlaylist:)];
  [_playlistOutline registerForDraggedTypes: [NSArray arrayWithObject: NSFilenamesPboardType]];
  [_mediaTable setAllowsMultipleSelection: YES];
  [_mediaTable setTarget: self];
  [_mediaTable setDoubleAction: @selector(playLibrarySelection:)];
  for (NSTableColumn *col in [_mediaTable tableColumns])
    [col setEditable: NO];

  _playlistPicker = [[NSPopUpButton alloc]
    initWithFrame: NSMakeRect(x, top, 196, 26) pullsDown: NO];
  [_playlistPicker setTarget: self];
  [_playlistPicker setAction: @selector(changePlaylist:)];
  [_playlistPicker setAutoresizingMask: NSViewMinYMargin];
  [content addSubview: _playlistPicker];
  RELEASE(_playlistPicker);
  _playlistName = [[NSTextField alloc] initWithFrame: NSMakeRect(x + 204, top, 200, 26)];
  [[_playlistName cell] setPlaceholderString: _(@"Playlist name")];
  [_playlistName setToolTip: _(@"Enter a name, then choose New or Rename")];
  [_playlistName setAutoresizingMask: NSViewMinYMargin];
  [content addSubview: _playlistName];
  RELEASE(_playlistName);

  struct {
    NSString *title;
    SEL action;
    CGFloat width;
    BOOL requiresNamedList;
  } buttons[] = {
    { _(@"New"), @selector(newPlaylist:), 68, NO },
    { _(@"Rename"), @selector(renamePlaylist:), 90, YES },
    { _(@"Delete"), @selector(deletePlaylist:), 82, YES },
    { _(@"Add Files…"), @selector(addFiles:), 110, NO },
    { _(@"Add Selected"), @selector(addLibrarySelection:), 136, YES },
    { _(@"Remove"), @selector(removeEntry:), 100, NO },
    { _(@"Up"), @selector(moveUp:), 65, NO },
    { _(@"Down"), @selector(moveDown:), 76, NO },
    { _(@"Play"), @selector(playPlaylist:), 90, NO }
  };
  _namedPlaylistButtons = [NSMutableArray new];
  CGFloat left = x + 412;
  for (NSUInteger i = 0; i < sizeof(buttons) / sizeof(buttons[0]); i++)
    {
      if (i == 3) left = x;
      NSButton *button = [[NSButton alloc]
        initWithFrame: NSMakeRect(left, i < 3 ? top : bottom, buttons[i].width, 28)];
      [button setTitle: buttons[i].title];
      [button setTarget: self];
      [button setAction: buttons[i].action];
      if (i < 3) [button setAutoresizingMask: NSViewMinYMargin];
      if (i == 4) [button setToolTip: _(@"Add videos selected in Media Library")];
      if (buttons[i].requiresNamedList) [_namedPlaylistButtons addObject: button];
      [content addSubview: button];
      RELEASE(button);
      left += buttons[i].width + 8;
    }
  [self selectPlaylist: nil];
}

- (void) savePlaylists
{
  [[NSUserDefaults standardUserDefaults] setObject: _playlists forKey: PlaylistsDefaultsKey];
  [self savePlayedVideos];
  [self reloadPlaylistViews];
}

- (void) setPlaylistName: (BOOL)rename
{
  NSString *name = [[_playlistName stringValue] stringByTrimmingCharactersInSet:
    [NSCharacterSet whitespaceAndNewlineCharacterSet]];
  if (![name length] || [_playlistPicker itemWithTitle: name] != nil
      || (rename && [self selectedPlaylist] == _playedVideos))
    {
      NSBeep();
      [_playlistName selectText: self];
      return;
    }
  [_playlists setObject: rename ? [self selectedPlaylist] : [NSMutableArray array]
                 forKey: name];
  if (rename)
    [_playlists removeObjectForKey: [_playlistPicker titleOfSelectedItem]];
  [self selectPlaylist: name];
  [self savePlaylists];
}

- (void) newPlaylist: (id)sender
{
  [self setPlaylistName: NO];
}

- (void) renamePlaylist: (id)sender
{
  [self setPlaylistName: YES];
}

- (void) deletePlaylist: (id)sender
{
  if ([self selectedPlaylist] == _playedVideos)
    return;
  NSString *name = [_playlistPicker titleOfSelectedItem];
  if (NSRunAlertPanel(_(@"Delete playlist"), _(@"Delete “%@”? Video files will be kept."),
      _(@"Delete"), _(@"Cancel"), nil, name) != NSAlertDefaultReturn)
    return;
  if (_playingPlaylist == [self selectedPlaylist])
    DESTROY(_playingPlaylist);
  [_playlists removeObjectForKey: name];
  [self selectPlaylist: nil];
  [self savePlaylists];
}

- (void) selectEntry: (NSInteger)row
{
  if (row >= 0 && row < (NSInteger)[[self selectedPlaylist] count])
    {
      [_playlistOutline selectRow: row byExtendingSelection: NO];
      [_playlistOutline scrollRowToVisible: row];
    }
  else
    [_playlistOutline deselectAll: self];
}

- (BOOL) insertPaths: (NSArray *)paths atIndex: (NSUInteger)index
{
  NSMutableArray *list = [self selectedPlaylist];
  NSUInteger start = index;
  if (index > [list count]) return NO;
  NSArray *types = [NSMovie movieUnfilteredFileTypes];
  for (id path in paths)
    {
      BOOL directory;
      if (![path isKindOfClass: [NSString class]] || [list containsObject: path]
          || ![[NSFileManager defaultManager] fileExistsAtPath: path isDirectory: &directory]
          || directory || ([types count] && ![types containsObject: [[path pathExtension] lowercaseString]]))
        continue;
      [list insertObject: path atIndex: index++];
      [self addPlayedVideoIfNeeded: path];
    }
  if (index == start) return NO;
  [self savePlaylists];
  [self selectEntry: start];
  return YES;
}

- (void) addFiles: (id)sender
{
  NSOpenPanel *panel = [NSOpenPanel openPanel];
  [panel setAllowedFileTypes: [NSMovie movieUnfilteredFileTypes]];
  [panel setAllowsMultipleSelection: YES];
  if ([panel runModal] == NSModalResponseOK)
    [self insertPaths: [panel filenames] atIndex: [[self selectedPlaylist] count]];
  [panel setAllowsMultipleSelection: NO];
}

- (void) addLibrarySelection: (id)sender
{
  NSArray *paths = [_playedVideos objectsAtIndexes: [_mediaTable selectedRowIndexes]];
  if (![self insertPaths: paths atIndex: [[self selectedPlaylist] count]])
    NSBeep();
}

- (void) removeEntry: (id)sender
{
  NSInteger row = [_playlistOutline selectedRow];
  NSMutableArray *list = [self selectedPlaylist];
  if (row < 0 || row >= (NSInteger)[list count]) return;
  [list removeObjectAtIndex: row];
  [self savePlaylists];
  [self selectEntry: MIN(row, (NSInteger)[list count] - 1)];
}

- (BOOL) moveEntryTo: (NSInteger)destination
{
  NSInteger row = [_playlistOutline selectedRow];
  NSMutableArray *list = [self selectedPlaylist];
  if (row < 0 || row >= (NSInteger)[list count] || destination < 0
      || destination >= (NSInteger)[list count] || destination == row)
    return NO;
  id path = RETAIN([list objectAtIndex: row]);
  [list removeObjectAtIndex: row];
  [list insertObject: path atIndex: destination];
  RELEASE(path);
  [self savePlaylists];
  [self selectEntry: destination];
  return YES;
}

- (void) moveUp: (id)sender
{
  [self moveEntryTo: [_playlistOutline selectedRow] - 1];
}

- (void) moveDown: (id)sender
{
  [self moveEntryTo: [_playlistOutline selectedRow] + 1];
}

// DataSource NSOutlineView

- (id) outlineView: (NSOutlineView *)ov
	     child: (NSInteger)c
	    ofItem: (id)item
{
  NSArray *list = [self selectedPlaylist];
  return item == nil && c >= 0 && c < (NSInteger)[list count]
    ? [list objectAtIndex: c] : nil;
}

- (BOOL) outlineView: (NSOutlineView *)ov
    isItemExpandable: (id)item
{
  return NO;
}

- (NSInteger) outlineView: (NSOutlineView *)ov
  numberOfChildrenOfItem: (id)item
{
  return item == nil ? [[self selectedPlaylist] count] : 0;
}

- (id) outlineView: (NSOutlineView *)ov
  objectValueForTableColumn: (NSTableColumn *)tc
  byItem: (id)item
{
  return [item lastPathComponent];
}

- (BOOL) outlineView: (NSOutlineView *)ov
          writeItems: (NSArray *)items
        toPasteboard: (NSPasteboard *)pboard
{
  [pboard declareTypes: [NSArray arrayWithObject: NSFilenamesPboardType] owner: nil];
  return [pboard setPropertyList: items forType: NSFilenamesPboardType];
}

- (NSDragOperation) outlineView: (NSOutlineView *)ov
                   validateDrop: (id <NSDraggingInfo>)info
                   proposedItem: (id)item
             proposedChildIndex: (NSInteger)index
{
  if (item != nil)
    [ov setDropItem: nil dropChildIndex: [ov rowForItem: item]];
  return [info draggingSource] == ov ? NSDragOperationMove : NSDragOperationCopy;
}

- (BOOL) outlineView: (NSOutlineView *)ov
          acceptDrop: (id <NSDraggingInfo>)info
                item: (id)item
          childIndex: (NSInteger)index
{
  if (index < 0) index = [[self selectedPlaylist] count];
  if ([info draggingSource] == ov)
    return [self moveEntryTo: index > [ov selectedRow] ? index - 1 : index];
  NSArray *paths = [[info draggingPasteboard] propertyListForType: NSFilenamesPboardType];
  return [paths isKindOfClass: [NSArray class]] && [self insertPaths: paths atIndex: index];
}

- (id) outlineView: (NSOutlineView *)ov
  persistentObjectForItem: (id)item
{
  if ([item isKindOfClass: [NSString class]])
    {
      return item;
    }

  return nil;
}

- (id) outlineView: (NSOutlineView *)ov
  itemForPersistentObject: (id)object
{
  if ([object isKindOfClass: [NSString class]]
      && [[self selectedPlaylist] containsObject: object])
    {
      return object;
    }

  return nil;
}

- (void) outlineView: (NSOutlineView *)ov
      setObjectValue: (id)object
      forTableColumn: (NSTableColumn *)tc
              byItem: (id)item
{
  // File names are read-only.
}

- (void) outlineView: (NSOutlineView *)ov
  sortDescriptorsDidChange: (NSArray *)oldSortDescriptors
{
}

- (NSArray *) outlineView: (NSOutlineView *)ov
namesOfPromisedFilesDroppedAtDestination: (NSURL *)dropDestination
          forDraggedItems: (NSArray *)items
{
  return nil;
}

// Window Delegate

- (void) windowWillClose: (NSNotification *)notification
{
  if ([notification object] != _window)
    {
      return;
    }

  // A seek may have queued a delayed restart of playback.
  [NSObject cancelPreviousPerformRequestsWithTarget: _movieView];
  [self stopTimeTimer];
  [_movieView stop: self];
  [_movieView setMovie: nil];
  DESTROY(_playingPlaylist);
  [self updatePlaybackControls];
  _seekingWithTimeSlider = NO;
  [_info setStringValue: @""];
  [_time setStringValue: @""];
  [_timeSlider setDoubleValue: 0.0];
  [self updateSubtitleControls];
}

- (NSSize) windowWillResize: (NSWindow *)sender
		     toSize: (NSSize)frameSize
{
  NSMovie *movie = [_movieView movie];
  
  if (movie != nil && sender == _window)
    {
      NSRect movieRect = [_movieView movieRect];
      
      if (movieRect.size.width > 0 && movieRect.size.height > 0)
      	{
      	  CGFloat aspectRatio = movieRect.size.width / movieRect.size.height;
      	  NSRect proposedContentRect =
            [sender contentRectForFrameRect: NSMakeRect(0, 0,
                                                        frameSize.width,
                                                        frameSize.height)];
          CGFloat widthChange = fabs(proposedContentRect.size.width
                                     - _lastMovieContentSize.width);
          CGFloat heightChange = fabs(proposedContentRect.size.height
                                      - _lastMovieContentSize.height);

          if (widthChange >= heightChange * aspectRatio)
            {
              proposedContentRect.size.height =
                round(proposedContentRect.size.width / aspectRatio);
            }
          else
            {
              proposedContentRect.size.width =
                round(proposedContentRect.size.height * aspectRatio);
            }

          frameSize =
            [sender frameRectForContentRect:
                      NSMakeRect(0, 0,
                                 proposedContentRect.size.width,
                                 proposedContentRect.size.height)].size;
      	}
    }

  return frameSize;
}

- (void) windowDidResize: (NSNotification *)notification
{
  if ([notification object] != _window || _adjustingMovieWindowSize)
    return;

  NSRect frame = [_window frame];
  NSSize size = [self windowWillResize: _window toSize: frame.size];

  // GNUstep's window-manager resize path can bypass windowWillResize:.
  // Correct the content proportions here as well, preserving the top left.
  if (fabs(size.width - frame.size.width) > 1.0
      || fabs(size.height - frame.size.height) > 1.0)
    {
      _adjustingMovieWindowSize = YES;
      frame.origin.y += frame.size.height - size.height;
      frame.size = size;
      [_window setFrame: frame display: YES];
      _adjustingMovieWindowSize = NO;
    }
  _lastMovieContentSize =
    [_window contentRectForFrameRect: [_window frame]].size;
}

- (BOOL) playVideoAtPath: (NSString *)filename sender: (id)sender
{
  NSMovie *movie = nil;
  NSURL *url = nil;

  if (filename == nil || ![[NSFileManager defaultManager] isReadableFileAtPath: filename])
    return NO;

  [NSObject cancelPreviousPerformRequestsWithTarget: _movieView];
  [self stopTimeTimer];
  // Reuse the playback backend. Creating a second NSMovieView can reset
  // libao's process-wide state while the previous view still owns a device.
  [_movieView stop: self];
  [_time setStringValue: @""];
  [_timeSlider setDoubleValue: 0.0];

  url = [NSURL fileURLWithPath: filename];

  if (url != nil)
    {
      movie = [[NSMovie alloc] initWithURL: url byReference: NO]; 

      if (movie != nil)
        {
          NSRect frame = NSZeroRect;

          [_movieView setMovie: movie];
          RELEASE(movie);
          [_movieView start: sender];
          // Loading and starting a movie can reset the backend's audio settings.
          [_movieView setVolume: [_volume floatValue]];
          [_movieView setMuted: [_mute state] == NSOnState];
          if (![_movieView isPlaying])
            {
              [_movieView setMovie: nil];
              [self updatePlaybackControls];
              [self updateSubtitleControls];
              return NO;
            }
          [self startTimeTimer];
          [self updateTimeLeft: nil];
          frame = [_movieView movieRect];

          // Resize and show the window...
          if (frame.size.width > 0 && frame.size.height > 0)
            {
              [self updateMovieWindowAspectRatio];
              _adjustingMovieWindowSize = YES;
              [_window setContentSize: frame.size];
              _adjustingMovieWindowSize = NO;
              _lastMovieContentSize =
                [_window contentRectForFrameRect: [_window frame]].size;
            }
          [_window setTitle: [filename lastPathComponent]];
          [_window makeKeyAndOrderFront: sender];
          [_controlsPanel orderFront: sender];
          [self cacheLengthForCurrentVideoAtPath: filename];

          return YES;
        }
    }

  return NO;
}

- (BOOL) openVideoAtPath: (NSString *)filename sender: (id)sender
{
  if ([self playVideoAtPath: filename sender: sender])
    {
      DESTROY(_playingPlaylist);
      if ([self addPlayedVideoIfNeeded: filename])
        {
          [self savePlayedVideos];
          [self reloadPlaylistViews];
        }

      return YES;
    }

  return NO;
}

- (BOOL) openVideoDocumentAtPath: (NSString *)filename
{
  NSDocument *document = nil;

  if (filename == nil)
    {
      return NO;
    }

  document =
    [[NSDocumentController sharedDocumentController]
      openDocumentWithContentsOfFile: filename
                              display: YES];

  return document != nil;
}

- (BOOL) addPlayedVideoIfNeeded: (NSString *)filename
{
  if (filename == nil || [_playedVideos containsObject: filename])
    {
      return NO;
    }

  [_playedVideos addObject: filename];
  return YES;
}

- (void) savePlayedVideos
{
  NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];

  [defaults setObject: _playedVideos forKey: PlayedVideosDefaultsKey];
  [defaults synchronize];
}

- (void) reloadPlaylistViews
{
  [_mediaTable reloadData];
  [_playlistOutline reloadData];
}

- (void) reconnectMovieControls
{
  [_previous setTarget: self];
  [_previous setAction: @selector(previousVideo:)];
  [_play setTarget: self];
  [_play setAction: @selector(togglePlayback:)];
  [_stop setTarget: self];
  [_stop setAction: @selector(stopPlayback:)];
  [_next setTarget: self];
  [_next setAction: @selector(nextVideo:)];
  [_previous setImage: [NSImage imageNamed: @"transport-previous"]];
  [_stop setImage: [NSImage imageNamed: @"transport-stop"]];
  [_next setImage: [NSImage imageNamed: @"transport-next"]];
}

- (void) updatePlaybackControls
{
  BOOL playing = [_movieView isPlaying];
  [_play setImage: [NSImage imageNamed:
    playing ? @"transport-pause" : @"transport-play"]];
  [_play setToolTip: playing ? _(@"Pause") : _(@"Play")];
}

- (IBAction) togglePlayback: (id)sender
{
  if ([_movieView movie] == nil)
    {
      [self playPlaylist: sender];
      return;
    }
  [NSObject cancelPreviousPerformRequestsWithTarget: _movieView];
  if ([_movieView isPlaying])
    {
      [_movieView stop: sender];
      [self stopTimeTimer];
    }
  else
    {
      [_movieView start: sender];
      [self startTimeTimer];
    }
  [self updateTimeLeft: nil];
}

- (IBAction) stopPlayback: (id)sender
{
  [NSObject cancelPreviousPerformRequestsWithTarget: _movieView];
  [_movieView stop: sender];
  if ([_movieView movie] != nil)
    [_movieView gotoBeginning: sender];
  [self stopTimeTimer];
  [self updateTimeLeft: nil];
}

- (void) playAdjacentVideo: (NSInteger)offset sender: (id)sender
{
  NSArray *list = _playingPlaylist ?: _playedVideos;
  NSString *path = [[[_movieView movie] URL] path];
  NSUInteger index = path == nil ? NSNotFound : [list indexOfObject: path];
  [self playList: list fromIndex: index == NSNotFound ? 0 : (NSInteger)index + offset
            step: offset sender: sender];
}

- (BOOL) playList: (NSArray *)list fromIndex: (NSInteger)index
             step: (NSInteger)step sender: (id)sender
{
  while (index >= 0 && index < (NSInteger)[list count])
    {
      if ([self playVideoAtPath: [list objectAtIndex: index] sender: sender])
        {
          ASSIGN(_playingPlaylist, list);
          if (list == [self selectedPlaylist])
            [self selectEntry: index];
          return YES;
        }
      index += step;
    }
  return NO;
}

- (void) playPlaylist: (id)sender
{
  NSInteger row = [_playlistOutline selectedRow];
  if (![self playList: [self selectedPlaylist] fromIndex: MAX(0, row)
                  step: 1 sender: sender])
    NSBeep();
}

- (void) playLibrarySelection: (id)sender
{
  NSInteger row = [_mediaTable clickedRow];
  if (row >= 0 && row < (NSInteger)[_playedVideos count])
    [self openVideoAtPath: [_playedVideos objectAtIndex: row] sender: sender];
}

- (IBAction) previousVideo: (id)sender
{
  [self playAdjacentVideo: -1 sender: sender];
}

- (IBAction) nextVideo: (id)sender
{
  [self playAdjacentVideo: 1 sender: sender];
}

- (void) updateMovieWindowAspectRatio
{
  NSRect movieRect = [_movieView movieRect];

  if (_window != nil
      && movieRect.size.width > 0
      && movieRect.size.height > 0)
    {
      [_window setContentAspectRatio: movieRect.size];
    }
}

- (void) attachControlsPanel
{
  NSRect windowFrame;
  NSRect controlsFrame;

  if (_window == nil || _controlsPanel == nil)
    {
      return;
    }

  windowFrame = [_window frame];
  controlsFrame = [_controlsPanel frame];
  controlsFrame.origin.x =
    NSMinX(windowFrame) + ((NSWidth(windowFrame) - NSWidth(controlsFrame)) / 2.0);
  controlsFrame.origin.y = NSMinY(windowFrame) - NSHeight(controlsFrame);
  [_controlsPanel setFrame: controlsFrame display: NO];
  // [_window addChildWindow: _controlsPanel ordered: NSWindowBelow];
  [_controlsPanel orderOut: self];
}

- (void) startTimeTimer
{
  if (_timeTimer != nil)
    {
      return;
    }

  _timeTimer = RETAIN([NSTimer scheduledTimerWithTimeInterval: 0.5
                                                       target: self
                                                     selector: @selector(updateTimeLeft:)
                                                     userInfo: nil
                                                      repeats: YES]);
}

- (void) stopTimeTimer
{
  if (_timeTimer != nil)
    {
      [_timeTimer invalidate];
      RELEASE(_timeTimer);
      _timeTimer = nil;
    }
}

- (void) updateTimeLeft: (NSTimer *)timer
{
  int64_t duration = [self durationForCurrentVideo];
  double position = 0.0;
  int64_t remaining = 0;

  [self updateSubtitleControls];
  [self updatePlaybackControls];

  if (_seekingWithTimeSlider)
    {
      return;
    }

  if (duration <= 0)
    {
      [_time setStringValue: @""];
      [_timeSlider setDoubleValue: 0.0];
      return;
    }

  if ([_movieView respondsToSelector: @selector(currentPosition)])
    {
      position = [_movieView currentPosition];
    }

  if (position < 0.0)
    {
      position = 0.0;
    }
  else if (position > 1.0)
    {
      position = 1.0;
    }

  remaining = (int64_t)((double)duration * (1.0 - position));
  [_time setStringValue: [self stringFromDuration: remaining]];
  [_timeSlider setDoubleValue: position];

  // GNUstep can keep playing at the last frame, whose timestamp is
  // slightly earlier than the duration. Wait for two identical samples.
  if (timer != nil && _playingPlaylist != nil
      && (position >= 1.0 || (position == _lastPosition && position > 0
                              && remaining < 250000)))
    {
      NSString *path = [[[_movieView movie] URL] path];
      NSUInteger index = [_playingPlaylist indexOfObject: path];
      if (index != NSNotFound
          && [self playList: _playingPlaylist fromIndex: index + 1 step: 1 sender: self])
        return;
      [self stopPlayback: self];
      return;
    }
  _lastPosition = timer == nil ? -1 : position;
  if (![_movieView isPlaying] && position >= 1.0)
    [self stopTimeTimer];
}

- (void) cacheLengthForCurrentVideoAtPath: (NSString *)filename
{
  NSString *length = @"";

  if (filename == nil)
    {
      return;
    }

  int64_t duration = [self durationForCurrentVideo];

  if (duration > 0)
    {
      length = [self stringFromDuration: duration];
    }

  [_videoLengths setObject: length forKey: filename];
  [self reloadPlaylistViews];
}

- (int64_t) durationForCurrentVideo
{
  if ([_movieView respondsToSelector: @selector(getDuration)])
    {
      return [_movieView getDuration];
    }

  return 0;
}

- (NSString *) lengthStringForVideoAtPath: (NSString *)filename
{
  NSString *cachedLength = [_videoLengths objectForKey: filename];

  if (cachedLength == nil)
    {
      cachedLength = @"";
    }

  return cachedLength;
}

- (NSString *) displayValueForVideoAtPath: (NSString *)filename
                         columnIdentifier: (id)identifier
{
  if ([identifier isEqualToString: @"column1"])
    {
      return [filename lastPathComponent];
    }
  else if ([identifier isEqualToString: @"column2"])
    {
      return [self lengthStringForVideoAtPath: filename];
    }

  return filename;
}

- (NSString *) stringFromDuration: (int64_t)duration
{
  NSInteger seconds = (NSInteger)((duration + 500000) / 1000000);
  NSInteger hours = seconds / 3600;
  NSInteger minutes = (seconds / 60) % 60;

  seconds = seconds % 60;
  if (hours > 0)
    {
      return [NSString stringWithFormat: @"%ld:%02ld:%02ld",
                       (long)hours, (long)minutes, (long)seconds];
    }

  return [NSString stringWithFormat: @"%ld:%02ld",
                   (long)minutes, (long)seconds];
}

@end
