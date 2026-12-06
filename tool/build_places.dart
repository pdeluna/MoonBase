// Builds assets/geo/places.tsv.gz from GeoNames cities1000.txt.
//
// 1. Download https://download.geonames.org/export/dump/cities1000.zip and
//    unzip it anywhere outside the repo.
// 2. fvm dart run tool/build_places.dart <path-to>/cities1000.txt
//
// Keeps populated places (feature class P): latitude, longitude and name,
// coordinates rounded to 4 decimals (about 11 m).
import 'dart:convert';
import 'dart:io';

void main(List<String> args) {
  if (args.length != 1) {
    stderr.writeln('usage: dart run tool/build_places.dart <cities1000.txt>');
    exitCode = 64;
    return;
  }
  final input = File(args.single);
  final out = StringBuffer();
  var kept = 0;
  for (final line in input.readAsLinesSync()) {
    final f = line.split('\t');
    if (f.length < 9 || f[6] != 'P') continue;
    final lat = double.tryParse(f[4]);
    final lng = double.tryParse(f[5]);
    final name = f[1].replaceAll('\t', ' ').trim();
    if (lat == null || lng == null || name.isEmpty) continue;
    out
      ..write(lat.toStringAsFixed(4))
      ..write('\t')
      ..write(lng.toStringAsFixed(4))
      ..write('\t')
      ..write(name)
      ..write('\n');
    kept++;
  }
  final bytes = gzip.encode(utf8.encode(out.toString()));
  final target = File('assets/geo/places.tsv.gz')..createSync(recursive: true);
  target.writeAsBytesSync(bytes);
  stdout.writeln('kept $kept places, wrote ${bytes.length} bytes to ${target.path}');
}
