import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'app_shell.dart';
import 'data/template_repository.dart';
import 'features/gym/exercise_detail_screen.dart';
import 'features/gym/gym_screen.dart';
import 'features/gym/template_editor_screen.dart';
import 'features/history/history_screen.dart';
import 'features/history/log_workout_route.dart';
import 'features/history/workout_detail_screen.dart';
import 'features/home/home_screen.dart';
import 'features/progress/progress_screen.dart';
import 'features/settings/settings_screen.dart';
import 'features/workout/workout_screen.dart';
import 'providers.dart';
import 'theme/app_icons.dart';
import 'widgets/adaptive.dart';

final rootNavigatorKey = GlobalKey<NavigatorState>(debugLabel: 'root');

final routerProvider = Provider<GoRouter>((ref) {
  final live = ref.read(initialLiveWorkoutProvider);
  final router = GoRouter(
    navigatorKey: rootNavigatorKey,
    initialLocation: live != null ? '/workout' : '/',
    routes: [
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => AppShell(shell: shell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/',
                builder: (_, _) => const ReadableWidth(child: HomeScreen()),
                routes: [
                  GoRoute(
                    path: 'workout',
                    parentNavigatorKey: rootNavigatorKey,
                    builder: (_, _) =>
                        const ReadableWidth(child: LiveWorkoutRoute()),
                    routes: [_exerciseRoute(fullScreen: true)],
                  ),
                  _workoutRoute('workouts/:workoutId'),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              ShellRoute(
                builder: (_, s, child) => ListDetail(
                  list: HistoryScreen(selectedId: _selected(s, 'workoutId')),
                  detail: child,
                ),
                routes: [
                  GoRoute(
                    path: '/history',
                    builder: (_, _) => const ListRoot(
                      list: HistoryScreen(),
                      placeholder: DetailPlaceholder(
                        icon: AppIcons.history,
                        text: 'Select a workout',
                      ),
                    ),
                    routes: [
                      GoRoute(
                        path: 'log/:workoutId',
                        parentNavigatorKey: rootNavigatorKey,
                        builder: (_, s) => ReadableWidth(
                          child: LogWorkoutRoute(
                            workoutId: _param(s, 'workoutId'),
                          ),
                        ),
                      ),
                      _workoutRoute(':workoutId', besideList: true),
                    ],
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/progress',
                builder: (_, _) => const ReadableWidth(child: ProgressScreen()),
                routes: [_exerciseRoute(), _workoutRoute('workout/:workoutId')],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              // Templates open a full-screen editor, so only Exercises splits.
              ShellRoute(
                builder: (_, s, child) => ListDetail(
                  enabled: _gymTab(s) == GymTab.exercises,
                  list: GymScreen(selectedId: _selected(s, 'exerciseId')),
                  detail: child,
                ),
                routes: [
                  GoRoute(
                    path: '/gym',
                    builder: (_, s) => ListRoot(
                      enabled: _gymTab(s) == GymTab.exercises,
                      list: GymScreen(tab: _gymTab(s)),
                      placeholder: const DetailPlaceholder(
                        icon: AppIcons.dumbbell,
                        text: 'Select an exercise',
                      ),
                    ),
                    routes: [
                      _exerciseRoute(besideList: true),
                      GoRoute(
                        path: 'template/:templateId',
                        parentNavigatorKey: rootNavigatorKey,
                        // `new` parses to null, which creates a template.
                        builder: (_, s) => ReadableWidth(
                          child: TemplateEditorScreen(
                            templateId: int.tryParse(
                              s.pathParameters['templateId']!,
                            ),
                            initialItems: s.extra as List<TemplateItem>?,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/settings',
                builder: (_, _) => const ReadableWidth(child: SettingsScreen()),
              ),
            ],
          ),
        ],
      ),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});

int _param(GoRouterState s, String name) => _selected(s, name) ?? -1;

/// The list row whose detail is open, if any.
int? _selected(GoRouterState s, String name) =>
    int.tryParse(s.pathParameters[name] ?? '');

GymTab _gymTab(GoRouterState s) => s.uri.queryParameters['tab'] == 'templates'
    ? GymTab.templates
    : GymTab.exercises;

/// Exercise and workout pages link to each other, so their routes nest
/// (`/gym/exercise/1/workout/2/exercise/3`). Each step gets a numbered path
/// parameter to keep them unique, and the chain ends at [_maxLinkLevel].
const _maxLinkLevel = 2;

String _id(String name, int level) => level == 0 ? name : '$name$level';

/// Keyed by id: picking another row in the list pane swaps the page in place.
Widget _detail(int id, Widget Function(int id) screen) =>
    ReadableWidth(key: ValueKey(id), child: screen(id));

/// Exercise detail, nested in each tab that links to it so back stays there.
/// [besideList] is for the first page of a list tab.
GoRoute _exerciseRoute({
  int level = 0,
  bool fullScreen = false,
  bool besideList = false,
}) => GoRoute(
  parentNavigatorKey: fullScreen ? rootNavigatorKey : null,
  path: 'exercise/:${_id('exerciseId', level)}',
  builder: (_, s) => _detail(
    _param(s, _id('exerciseId', level)),
    (id) => ExerciseDetailScreen(
      exerciseId: id,
      canOpenWorkouts: level < _maxLinkLevel,
      besideList: besideList,
    ),
  ),
  routes: [
    if (level < _maxLinkLevel)
      _workoutRoute(
        'workout/:${_id('workoutId', level + 1)}',
        level: level + 1,
        fullScreen: fullScreen,
      ),
  ],
);

/// Workout detail with its full-screen editor and exercise links.
GoRoute _workoutRoute(
  String path, {
  int level = 0,
  bool fullScreen = false,
  bool besideList = false,
}) => GoRoute(
  parentNavigatorKey: fullScreen ? rootNavigatorKey : null,
  path: path,
  builder: (_, s) => _detail(
    _param(s, _id('workoutId', level)),
    (id) => WorkoutDetailScreen(workoutId: id, besideList: besideList),
  ),
  routes: [
    GoRoute(
      path: 'edit',
      parentNavigatorKey: rootNavigatorKey,
      builder: (_, s) => ReadableWidth(
        child: WorkoutScreen(workoutId: _param(s, _id('workoutId', level))),
      ),
    ),
    _exerciseRoute(level: level, fullScreen: fullScreen),
  ],
);
