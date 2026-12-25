/* 
   Project: VideoPlayer

   Author: Gregory John Casamento,,,

   Created: 2025-06-03 03:09:42 -0400 by heron
   
   Application Controller
*/
 
#ifndef _PCAPPPROJ_APPCONTROLLER_H
#define _PCAPPPROJ_APPCONTROLLER_H

#import <Foundation/Foundation.h>
#import <AppKit/AppKit.h>

@interface AppController : NSObject <NSTableViewDelegate, NSTableViewDataSource, NSWindowDelegate, NSOutlineViewDataSource>
{
  IBOutlet NSWindow *_window;
  IBOutlet NSMovieView *_movieView;
  IBOutlet NSPanel *_controlsPanel;
  IBOutlet NSPanel *_mediaPanel;
  IBOutlet NSTableView *_mediaTable;
  IBOutlet NSOutlineView *_playlistOutline;
  IBOutlet NSSlider *_volume;
  IBOutlet NSSwitch *_mute;
  IBOutlet NSTextField *_info;
  IBOutlet NSTextField *_time;
  IBOutlet NSSlider *_timeSlider;

  IBOutlet NSButton *_previous;
  IBOutlet NSButton *_play;
  IBOutlet NSButton *_stop;
  IBOutlet NSButton *_next;
  IBOutlet NSTextField *_volumeLevel;
  NSButton *_subtitles;
  NSPopUpButton *_subtitleStream;
  NSArray *_subtitleStreams;
  
  NSMutableArray *_playedVideos;
  NSMutableDictionary *_videoLengths;
  NSTimer *_timeTimer;
  NSMutableDictionary *_playlists;
  NSPopUpButton *_playlistPicker;
  NSTextField *_playlistName;
  NSMutableArray *_namedPlaylistButtons;
  NSArray *_playingPlaylist;
  double _lastPosition;
  BOOL _seekingWithTimeSlider;
  BOOL _adjustingMovieWindowSize;
  NSSize _lastMovieContentSize;
}

// Class methods...
+ (void)  initialize;

// Notification methods...
- (void) applicationDidFinishLaunching: (NSNotification *)aNotif;
- (void) applicationWillTerminate: (NSNotification *)aNotif;
- (BOOL) application: (NSApplication *)application
	    openFile: (NSString *)fileName;

// Document playback support.
- (BOOL) openVideoAtPath: (NSString *)filename sender: (id)sender;

// Actions...
- (IBAction) previousVideo: (id)sender;
- (IBAction) nextVideo: (id)sender;
- (IBAction) togglePlayback: (id)sender;
- (IBAction) stopPlayback: (id)sender;
- (IBAction) showPrefPanel: (id)sender;
- (IBAction) openFile: (id)sender;
- (IBAction) volume: (id)sender;
- (IBAction) mute: (id)sender;
- (IBAction) time: (id)sender;
- (IBAction) toggleSubtitles: (id)sender;
- (IBAction) selectSubtitleStream: (id)sender;

@end

#endif
