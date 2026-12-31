import 'package:campus_schedule/design/app_tokens.dart';
import 'package:campus_schedule/ui/common/app_header_layout.dart';
import 'package:campus_schedule/ui/common/app_theme.dart';
import 'package:campus_schedule/ui/teaching/teaching_grade_skeleton.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'six-character title wraps 4 + 2 at full scale without adding a line',
    (tester) async {
      const title = '课程成绩查询';
      const style = TextStyle(fontSize: 34, fontFamily: 'Ahem');
      for (final scale in [1.5, 2.0]) {
        await tester.pumpWidget(
          Center(
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: MediaQuery(
                data: MediaQueryData(textScaler: TextScaler.linear(scale)),
                child: Builder(
                  builder: (context) {
                    final layout = AppHeaderLayout.measure(
                      context,
                      width: 320,
                      title: title,
                      expandedStyle: style,
                      collapsedStyle: const TextStyle(fontSize: 22),
                      leadingWidth: 48,
                      actionsWidth: 104,
                    );
                    expect(layout.split, isTrue);
                    expect(
                      layout.collapsedHeight -
                          layout.rowHeight -
                          4 -
                          layout.smallHeight,
                      12,
                    );
                    return SizedBox(
                      width: layout.expandedWidth,
                      child: const Text(title, style: style),
                    );
                  },
                ),
              ),
            ),
          ),
        );
        final paragraph = tester.renderObject<RenderParagraph>(
          find.text(title),
        );
        final boxes = paragraph.getBoxesForSelection(
          const TextSelection(baseOffset: 0, extentOffset: 6),
        );
        expect(boxes, hasLength(2));
        expect(boxes.first.right - boxes.first.left, 4 * 34 * scale);
        expect(boxes.last.right - boxes.last.left, 2 * 34 * scale);
        expect(paragraph.textScaler.scale(34), 34 * scale);
      }
    },
  );
  testWidgets(
    '320dp, 192 theme, scale, motion, action and leading combinations',
    (tester) async {
      var count = 0;
      for (final dark in [false, true]) {
        final theme = appTheme(dark ? Brightness.dark : Brightness.light);
        for (final hc in [false, true]) {
          for (final reduced in [false, true]) {
            for (final scale in [1.0, 1.5, 2.0]) {
              await tester.pumpWidget(
                Directionality(
                  textDirection: TextDirection.ltr,
                  child: Theme(
                    data: theme,
                    child: MediaQuery(
                      data: MediaQueryData(
                        size: const Size(320, 720),
                        disableAnimations: reduced,
                        highContrast: hc,
                        textScaler: TextScaler.linear(scale),
                      ),
                      child: Builder(
                        builder: (context) {
                          for (final leading in [0.0, 48.0]) {
                            for (final actions in [0.0, 48.0, 56.0, 104.0]) {
                              final layout = AppHeaderLayout.measure(
                                context,
                                width: 320,
                                title: '课程成绩查询',
                                expandedStyle: theme.textTheme.headlineLarge!,
                                collapsedStyle: theme.textTheme.titleLarge!,
                                leadingWidth: leading,
                                actionsWidth: actions,
                              );
                              expect(layout.expansion, greaterThan(0));
                              expect(
                                layout.smallHeight,
                                lessThanOrEqualTo(layout.collapsedHeight),
                              );
                              if (!layout.split) {
                                expect(
                                  layout.smallLeft,
                                  greaterThanOrEqualTo(leading),
                                );
                                expect(
                                  layout.smallLeft + layout.smallWidth,
                                  lessThanOrEqualTo(320 - actions),
                                );
                              } else {
                                expect(
                                  layout.collapsedHeight,
                                  greaterThanOrEqualTo(
                                    layout.rowHeight + layout.smallHeight,
                                  ),
                                );
                              }
                              if (scale > 1) expect(layout.adaptive, isTrue);
                            }
                          }
                          for (final width in [291.0, 292.0, 295.0, 296.0]) {
                            expect(
                              gradeCardStacked(context, width),
                              scale > 1.4 || width < 292,
                            );
                          }
                          return const SizedBox();
                        },
                      ),
                    ),
                  ),
                ),
              );
              count += 8;
            }
          }
        }
      }
      expect(count, 192);
      expect(AppLayout.pageHorizontalInset(360), 16);
      expect(AppLayout.pageHorizontalInset(361), 24);
    },
  );
}
