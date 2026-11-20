import '../../data/models.dart';

/// Read-only relationships shared by task display, project inheritance and
/// subtree operations. Iterative traversals tolerate historical missing parents
/// and defensive raw cycles without hiding tasks or overflowing the call stack.
class TaskHierarchy {
  TaskHierarchy(Iterable<FocusTask> tasks) {
    _byId = {for (final task in tasks) task.id: task};
    for (final task in _byId.values) {
      final parentId = task.parentId;
      if (parentId != null) {
        (_children[parentId] ??= []).add(task);
      }
    }
  }

  late final Map<String, FocusTask> _byId;
  final Map<String, List<FocusTask>> _children = {};

  FocusTask? parentOf(FocusTask task) => _byId[task.parentId];

  Iterable<FocusTask> ancestorsOf(FocusTask task) sync* {
    final visited = <String>{task.id};
    var parent = parentOf(task);
    while (parent != null && visited.add(parent.id)) {
      yield parent;
      parent = parentOf(parent);
    }
  }

  int depthOf(FocusTask task) => ancestorsOf(task).length;

  /// Explicit project assignment overrides inherited assignment. A deleted
  /// project's historical ID is preserved rather than replaced by an ancestor.
  String? projectIdOf(FocusTask task) {
    if (task.projectId != null) return task.projectId;
    for (final ancestor in ancestorsOf(task)) {
      if (ancestor.projectId != null) return ancestor.projectId;
    }
    return null;
  }

  /// Includes the selected task and every reachable known descendant exactly
  /// once, including descendants in other date buckets or explicit projects.
  List<FocusTask> subtreeOf(String id) {
    if (!_byId.containsKey(id)) return const [];
    final result = <FocusTask>[];
    final visited = <String>{};
    final pending = <String>[id];
    while (pending.isNotEmpty) {
      final current = pending.removeLast();
      if (!visited.add(current)) continue;
      final task = _byId[current];
      if (task != null) result.add(task);
      final children = _children[current];
      if (children != null) {
        pending.addAll(children.reversed.map((child) => child.id));
      }
    }
    return result;
  }

  /// Keeps the caller's sibling/root ordering but puts visible descendants
  /// beneath their nearest visible ancestor. Filtered-out or missing ancestors
  /// do not discard a child. Raw cycles are emitted once as a bounded fallback.
  List<FocusTask> orderVisible(Iterable<FocusTask> tasks) {
    final sorted = {for (final task in tasks) task.id: task};
    final children = <String, List<FocusTask>>{};
    final roots = <FocusTask>[];
    for (final task in sorted.values) {
      String? visibleParent;
      for (final ancestor in ancestorsOf(task)) {
        if (sorted.containsKey(ancestor.id)) {
          visibleParent = ancestor.id;
          break;
        }
      }
      if (visibleParent == null) {
        roots.add(task);
      } else {
        (children[visibleParent] ??= []).add(task);
      }
    }
    final result = <FocusTask>[];
    final visited = <String>{};
    void appendBranch(FocusTask root) {
      final pending = <FocusTask>[root];
      while (pending.isNotEmpty) {
        final task = pending.removeLast();
        if (!visited.add(task.id)) continue;
        result.add(task);
        final descendants = children[task.id];
        if (descendants != null) pending.addAll(descendants.reversed);
      }
    }

    for (final root in roots) {
      appendBranch(root);
    }
    for (final task in sorted.values) {
      appendBranch(task);
    }
    return result;
  }
}
