import 'dart:math';

import 'package:latlong2/latlong.dart';

class AccelSample {
  final double x;
  final double y;
  final double z;

  const AccelSample(this.x, this.y, this.z);

  double get total => sqrt(x * x + y * y + z * z);
}

class Stats {
  final double mean;
  final double max;
  final double min;

  const Stats({required this.mean, required this.max, required this.min});
}

class MapMeasurement {
  final LatLng location;
  final DateTime timestamp;
  final List<AccelSample> samples;

  const MapMeasurement({
    required this.location,
    required this.timestamp,
    required this.samples,
  });

  static Stats _stats(Iterable<double> values) {
    if (values.isEmpty) return const Stats(mean: 0, max: 0, min: 0);
    double sum = 0, minV = values.first, maxV = values.first;
    int count = 0;
    for (final v in values) {
      sum += v;
      if (v < minV) minV = v;
      if (v > maxV) maxV = v;
      count++;
    }
    return Stats(mean: sum / count, max: maxV, min: minV);
  }

  Stats get statsX => _stats(samples.map((s) => s.x));
  Stats get statsY => _stats(samples.map((s) => s.y));
  Stats get statsZ => _stats(samples.map((s) => s.z));
  Stats get statsTotal => _stats(samples.map((s) => s.total));
}
