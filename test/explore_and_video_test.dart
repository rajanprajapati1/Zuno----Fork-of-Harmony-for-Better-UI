import 'package:flutter_test/flutter_test.dart';
import 'package:zuno/services/music_video_service.dart';

void main() {
  test('parseMusicVideoCounterpart parses counterpart videoId and segmentMap',
      () {
    final sampleResponse = {
      'contents': {
        'singleColumnMusicWatchNextResultsRenderer': {
          'tabbedRenderer': {
            'watchNextTabbedResultsRenderer': {
              'tabs': [
                {
                  'tabRenderer': {
                    'content': {
                      'musicQueueRenderer': {
                        'content': {
                          'playlistPanelRenderer': {
                            'contents': [
                              {
                                'playlistPanelVideoWrapperRenderer': {
                                  'primaryRenderer': {
                                    'playlistPanelVideoRenderer': {
                                      'videoId': 'AUDIO_ID_1',
                                    },
                                  },
                                  'counterpart': [
                                    {
                                      'counterpartRenderer': {
                                        'playlistPanelVideoRenderer': {
                                          'videoId': 'VIDEO_ID_1',
                                        },
                                      },
                                      'segmentMap': {
                                        'segment': [
                                          {
                                            'primaryVideoStartTimeMilliseconds':
                                                '0',
                                            'counterpartVideoStartTimeMilliseconds':
                                                '15000',
                                            'durationMilliseconds': '60000',
                                          }
                                        ],
                                      },
                                    }
                                  ],
                                },
                              }
                            ],
                          },
                        },
                      },
                    },
                  },
                }
              ],
            },
          },
        },
      },
    };

    final counterpart = MusicVideoService.parseMusicVideoCounterpart(
      sampleResponse,
      'AUDIO_ID_1',
    );
    expect(counterpart, isNotNull);
    expect(counterpart!.targetVideoId, 'VIDEO_ID_1');
    expect(counterpart.positionMap, isNotNull);
    expect(counterpart.positionMap!.mapPosition(10000), 25000);
    expect(counterpart.positionMap!.reversed().mapPosition(25000), 10000);
  });
}
