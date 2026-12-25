

import '../../data/database.dart';
import '../../data/template_repository.dart';
import '../../domain/units.dart';

typedef FolderSection = ({
  TemplateFolder folder,
  List<TemplateDetail> templates,
});

/// Templates split into those outside any folder and one list per folder, in
/// folder order. Without folders, [unfiled] is the whole list.
class TemplateSections {
  const TemplateSections(this.unfiled, this.folders);
  final List<TemplateDetail> unfiled;
  final List<FolderSection> folders;
}

TemplateSections groupTemplates(
  List<TemplateDetail> templates,
  List<TemplateFolder> folders,
) {
  final byFolder = {for (final f in folders) f.id: <TemplateDetail>[]};
  final unfiled = <TemplateDetail>[];
  for (final d in templates) {
    (byFolder[d.template.folderId] ?? unfiled).add(d);
  }
  return TemplateSections(unfiled, [
    for (final f in folders) (folder: f, templates: byFolder[f.id]!),
  ]);
}

/// [allIds] with the ids of one section replaced by [newSection], which
/// reorders that section and leaves the others where they are.
List<int> reorderWithin(
  List<int> allIds,
  List<int> sectionIds,
  List<int> newSection,
) {
  final slots = sectionIds.toSet();
  final it = newSection.iterator;
  return [
    for (final id in allIds)
      slots.contains(id) && it.moveNext() ? it.current : id,
  ];
}

/// Names a template card's exercises, joining supersets with “+”.
String templateSummary(List<TemplateItem> items) {
  final parts = <String>[];
  for (var i = 0; i < items.length; i++) {
    final name = items[i].exercise.name;
    final g = items[i].supersetGroup;
    if (g != null && i > 0 && items[i - 1].supersetGroup == g) {
      parts[parts.length - 1] += ' + $name';
    } else {
      parts.add(name);
    }
  }
  return parts.join(' · ');
}

/// "4 exercises · 13 sets".
String templateCounts(List<TemplateItem> items) {
  final sets = items.fold(0, (n, i) => n + i.sets.length);
  return '${fmtCount(items.length, 'exercise')} · ${fmtCount(sets, 'set')}';
}
