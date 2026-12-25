import 'package:material_ui/material_ui.dart';


Future<T?> showAppSheet<T>(BuildContext context, WidgetBuilder builder) =>
    showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      useRootNavigator: true,
      builder: (ctx) {
        // Keep content clear of both the keyboard and the gesture bar.
        final inset = MediaQuery.viewInsetsOf(ctx).bottom;
        final safe = MediaQuery.paddingOf(ctx).bottom;
        return Padding(
          padding: EdgeInsets.only(bottom: inset > safe ? inset : safe),
          child: MediaQuery.removePadding(
            context: ctx,
            removeBottom: true,
            child: Builder(builder: builder),
          ),
        );
      },
    );
