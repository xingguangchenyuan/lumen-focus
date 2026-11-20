import 'dart:convert';
import 'dart:io';

import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';

/// Promotes reviewed two-language interpolated strings to typed ICU messages.
/// Run only against frozen source scopes, followed by flutter gen-l10n.
void main(List<String> scopes) {
  final englishFile = File('lib/l10n/app_en.arb');
  final chineseFile = File('lib/l10n/app_zh.arb');
  final english =
      jsonDecode(englishFile.readAsStringSync()) as Map<String, dynamic>;
  final chinese =
      jsonDecode(chineseFile.readAsStringSync()) as Map<String, dynamic>;
  var changed = 0;
  for (final scope in scopes) {
    final entity = FileSystemEntity.typeSync(scope);
    final files = entity == FileSystemEntityType.file
        ? [File(scope)]
        : Directory(scope)
              .listSync(recursive: true)
              .whereType<File>()
              .where((file) => file.path.endsWith('.dart'));
    for (final file in files) {
      final source = file.readAsStringSync();
      final visitor = _Messages(english, chinese);
      parseString(
        content: source,
        throwIfDiagnostics: true,
      ).unit.accept(visitor);
      var result = source;
      for (final change in visitor.changes.reversed) {
        result = result.replaceRange(change.offset, change.end, change.text);
      }
      if (result != source) {
        file.writeAsStringSync(result);
        changed += visitor.changes.length;
      }
    }
  }
  const encoder = JsonEncoder.withIndent('  ');
  englishFile.writeAsStringSync('${encoder.convert(english)}\n');
  chineseFile.writeAsStringSync('${encoder.convert(chinese)}\n');
  stdout.writeln('Promoted $changed interpolated messages.');
}

class _Edit {
  const _Edit(this.offset, this.end, this.text);
  final int offset, end;
  final String text;
}

class _Messages extends RecursiveAstVisitor<void> {
  _Messages(this.english, this.chinese);
  final Map<String, dynamic> english, chinese;
  final List<_Edit> changes = [];

  @override
  void visitMethodInvocation(MethodInvocation node) {
    final arguments = node.argumentList.arguments;
    if (node.methodName.name != 't' ||
        arguments.length != 2 ||
        node.target == null) {
      super.visitMethodInvocation(node);
      return;
    }
    final expressions = <String>[];
    String? message(Expression literal) {
      if (literal is SimpleStringLiteral) return literal.value;
      if (literal is! StringInterpolation) return null;
      final buffer = StringBuffer();
      for (final part in literal.elements) {
        if (part is InterpolationString) {
          buffer.write(part.value);
        } else if (part is InterpolationExpression) {
          final expression = part.expression.toSource();
          var index = expressions.indexOf(expression);
          if (index < 0) {
            index = expressions.length;
            expressions.add(expression);
          }
          buffer.write('{value$index}');
        }
      }
      return buffer.toString();
    }

    final zh = message(arguments[0].argumentExpression),
        en = message(arguments[1].argumentExpression);
    if (zh == null || en == null || expressions.isEmpty) {
      super.visitMethodInvocation(node);
      return;
    }
    var hash = 0x811c9dc5;
    for (final value in utf8.encode('$zh\u0000$en')) {
      hash = ((hash ^ value) * 0x01000193) & 0xffffffff;
    }
    final key = 'message${hash.toRadixString(16).padLeft(8, '0')}';
    english[key] = en;
    chinese[key] = zh;
    english['@$key'] = {
      'placeholders': {
        for (var i = 0; i < expressions.length; i++)
          'value$i': {'type': 'String'},
      },
    };
    changes.add(
      _Edit(
        node.offset,
        node.end,
        '${node.target!.toSource()}.l10n.$key(${expressions.map((value) => '($value).toString()').join(', ')})',
      ),
    );
  }
}
