import 'dart:io';

import 'package:args/args.dart';
import 'package:liquid_codegen/liquid_codegen.dart';
import 'package:path/path.dart' as p;

/// CLI entrypoint: `dart run liquid_codegen -i events.yaml -o lib/events.g.dart`
void main(List<String> args) {
  final parser = ArgParser()
    ..addOption(
      'input',
      abbr: 'i',
      help: 'Path to the events YAML file.',
      mandatory: true,
    )
    ..addOption(
      'output',
      abbr: 'o',
      help: 'Path to the generated Dart library.',
      mandatory: true,
    )
    ..addFlag(
      'help',
      abbr: 'h',
      negatable: false,
      help: 'Show usage.',
    );

  late final ArgResults results;
  try {
    results = parser.parse(args);
  } on FormatException catch (e) {
    stderr.writeln(e.message);
    stderr.writeln(parser.usage);
    exitCode = 64;
    return;
  }

  if (results['help'] as bool) {
    stdout.writeln('Generate typed LiquidEvent classes from YAML.\n');
    stdout.writeln(parser.usage);
    return;
  }

  final inputPath = results['input'] as String;
  final outputPath = results['output'] as String;
  final inputFile = File(inputPath);
  if (!inputFile.existsSync()) {
    stderr.writeln('Input not found: $inputPath');
    exitCode = 66;
    return;
  }

  try {
    final schema = parseEventSchema(inputFile.readAsStringSync());
    final code = generateEventsLibrary(schema);
    final outFile = File(outputPath);
    outFile.parent.createSync(recursive: true);
    outFile.writeAsStringSync(code);
    stdout.writeln(
      'Wrote ${schema.events.length} event(s) → ${p.normalize(outputPath)}',
    );
  } on Object catch (e) {
    stderr.writeln('Codegen failed: $e');
    exitCode = 1;
  }
}
