import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';

import 'map_config.dart';
import 'measurement.dart';

String formatDate(DateTime date) {
  final day = date.day.toString().padLeft(2, '0');
  final month = date.month.toString().padLeft(2, '0');
  final year = date.year.toString();
  final hour = date.hour.toString().padLeft(2, '0');
  final minute = date.minute.toString().padLeft(2, '0');
  final second = date.second.toString().padLeft(2, '0');
  return '$day.$month.$year $hour:$minute:$second';
}

// lista wynikow

class ResultsPage extends StatelessWidget {
  final List<MapMeasurement> measurements;
  final BaseMap baseMap;
  final String? bdotLayer;

  const ResultsPage({
    super.key,
    required this.measurements,
    required this.baseMap,
    required this.bdotLayer,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Zapisane wyniki'),
        backgroundColor: kMainGreen,
        foregroundColor: Colors.white,
      ),
      body: measurements.isEmpty
          ? const Center(
              child: Text(
                'Brak zapisanych pomiarów',
                style: TextStyle(fontSize: 20),
              ),
            )
          : ListView.separated(
              itemCount: measurements.length,
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemBuilder: (context, index) {
                final m = measurements[index];
                return ListTile(
                  leading: CircleAvatar(
                    backgroundColor: kMainGreen,
                    foregroundColor: Colors.white,
                    child: Text('${index + 1}'),
                  ),
                  title: Text(
                    'Pomiar ${index + 1}',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  subtitle: Text(
                    '${formatDate(m.timestamp)}\n'
                    '|a| = ${m.statsTotal.mean.toStringAsFixed(3)} m/s²',
                  ),
                  isThreeLine: true,
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => MeasurementDetailsPage(
                          measurements: measurements,
                          selectedIndex: index,
                          baseMap: baseMap,
                          bdotLayer: bdotLayer,
                        ),
                      ),
                    );
                  },
                );
              },
            ),
    );
  }
}

// mapa i stattystyki

class MeasurementDetailsPage extends StatelessWidget {
  final List<MapMeasurement> measurements;
  final int selectedIndex;
  final BaseMap baseMap;
  final String? bdotLayer;

  const MeasurementDetailsPage({
    super.key,
    required this.measurements,
    required this.selectedIndex,
    required this.baseMap,
    required this.bdotLayer,
  });

  Widget _cell(String text, {bool bold = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: 13,
          fontWeight: bold ? FontWeight.bold : FontWeight.normal,
        ),
      ),
    );
  }

  TableRow _row(String label, double x, double y, double z, double total) {
    String f(double v) => v.toStringAsFixed(3);
    return TableRow(children: [
      _cell(label, bold: true),
      _cell(f(x)),
      _cell(f(y)),
      _cell(f(z)),
      _cell(f(total)),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final selected = measurements[selectedIndex];
    final portrait =
        MediaQuery.of(context).orientation == Orientation.portrait;

    final sx = selected.statsX;
    final sy = selected.statsY;
    final sz = selected.statsZ;
    final st = selected.statsTotal;

    // wybor punktu pomiarowego
    final markers = <Marker>[
      for (int i = 0; i < measurements.length; i++)
        if (i != selectedIndex)
          Marker(
            point: measurements[i].location,
            width: 30,
            height: 30,
            child: const Icon(Icons.fiber_manual_record,
                color: Colors.blue, size: 25),
          ),
      Marker(
        point: selected.location,
        width: 40,
        height: 40,
        child: const Icon(Icons.location_pin, color: Colors.red, size: 40),
      ),
    ];

    final mapPart = FlutterMap(
      options: MapOptions(
        initialCenter: selected.location,
        initialZoom: 17,
        minZoom: 5,
        maxZoom: 19,
      ),
      children: [
        buildBaseLayer(baseMap, bdotLayer),
        MarkerLayer(markers: markers),
        RichAttributionWidget(
          attributions: [baseMapAttribution(baseMap, bdotLayer)],
        ),
      ],
    );

    final statsPart = SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Pomiar ${selectedIndex + 1}',
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 4),
          Text(formatDate(selected.timestamp)),
          Text(
            'Pozycja: ${selected.location.latitude.toStringAsFixed(6)}, '
            '${selected.location.longitude.toStringAsFixed(6)}',
          ),
          Text('Liczba odczytów: ${selected.samples.length}'),
          const SizedBox(height: 12),
          const Text('Statystyki (m/s²)',
              style: TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 6),
          Table(
            border: TableBorder.all(color: Colors.grey.shade300),
            columnWidths: const {0: FlexColumnWidth(1.6)},
            children: [
              TableRow(
                decoration: const BoxDecoration(color: kLightGreen),
                children: [
                  _cell('', bold: true),
                  _cell('X', bold: true),
                  _cell('Y', bold: true),
                  _cell('Z', bold: true),
                  _cell('|a|', bold: true),
                ],
              ),
              _row('Średnia', sx.mean, sy.mean, sz.mean, st.mean),
              _row('Maksimum', sx.max, sy.max, sz.max, st.max),
              _row('Minimum', sx.min, sy.min, sz.min, st.min),
            ],
          ),
        ],
      ),
    );

    return Scaffold(
      appBar: AppBar(
        title: Text('Pomiar ${selectedIndex + 1}'),
        backgroundColor: kMainGreen,
        foregroundColor: Colors.white,
      ),
      // ekran - mapa/statystyki
      body: Flex(
        direction: portrait ? Axis.vertical : Axis.horizontal,
        children: [
          Expanded(child: mapPart),
          Expanded(child: statsPart),
        ],
      ),
    );
  }
}
