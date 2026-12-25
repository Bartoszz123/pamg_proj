import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:geolocator/geolocator.dart';
import 'package:sensors_plus/sensors_plus.dart';
import 'package:share_plus/share_plus.dart';
import 'package:path_provider/path_provider.dart';

import 'login.dart';
import 'map_config.dart';
import 'measurement.dart';
import 'results.dart';

// 3kortny * 10sekund
const int kSamplesPerMeasurement = 3;
const int kSampleIntervalSeconds = 10;

class MapPage extends StatefulWidget {
  const MapPage({super.key});

  @override
  State<MapPage> createState() => _MapPageState();
}

class _MapPageState extends State<MapPage> {
  final MapController mapController = MapController();

  final List<MapMeasurement> measurements = [];

// niezapisany pomiar
  MapMeasurement? pendingMeasurement;

  bool isMeasuring = false;
  String measuringStatus = '';
  double measuringProgress = 0;

// podklad mapowy
  BaseMap baseMap = BaseMap.bdot;
  String? bdotLayer;

  StreamSubscription<AccelerometerEvent>? accelerometerSubscription;
  AccelerometerEvent? _latestEvent;

  @override
  void initState() {
    super.initState();
    _loadBdotLayer();
  }

  @override
  void dispose() {
    _stopAccelerometer();
    mapController.dispose();
    super.dispose();
  }


  void _showMessage(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  String _f(double v) => v.toStringAsFixed(3);

  void _stopAccelerometer() {
    accelerometerSubscription?.cancel();
    accelerometerSubscription = null;
    _latestEvent = null;
  }

  Future<void> _loadBdotLayer() async {
    final name = await fetchBdotLayerName();
    if (!mounted) return;
    setState(() {
      bdotLayer = name;
    });
    if (name == null) {
      _showMessage(
          'Nie udało się pobrać warstwy BDOT10k. Wyświetlony podkład: OpenStreetMap.');
    }
  }

  //pomiar

  void _abortMeasurement(String message) {
    _stopAccelerometer();
    if (mounted) {
      setState(() {
        isMeasuring = false;
      });
    }
    _showMessage(message);
  }

  Future<bool> _waitForFirstEvent() async {
    for (int i = 0; i < 30; i++) {
      if (_latestEvent != null) return true;
      await Future.delayed(const Duration(milliseconds: 100));
      if (!mounted || !isMeasuring) return false;
    }
    return _latestEvent != null;
  }

  Future<void> startMeasurement() async {
    if (isMeasuring) return;

    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      _showMessage('Lokalizacja w telefonie jest wyłączona.');
      return;
    }

    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      _showMessage('Brak uprawnień do lokalizacji.');
      return;
    }

    if (!mounted) return;
    setState(() {
      isMeasuring = true;
      pendingMeasurement = null; // nowy pomiar zastępuje niezapisany
      measuringStatus = 'Ustalanie pozycji GPS...';
      measuringProgress = 0;
    });

    // pozycja
    Position position;
    try {
      position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.best,
          timeLimit: Duration(seconds: 20),
        ),
      );
    } catch (_) {
      _abortMeasurement(
          'Nie udało się ustalić pozycji GPS. Spróbuj na zewnątrz lub przy oknie.');
      return;
    }
    if (!mounted || !isMeasuring) return;

    final location = LatLng(position.latitude, position.longitude);
    mapController.move(location, 17);

    // odczyt akcelerometru
    _latestEvent = null;
    accelerometerSubscription = accelerometerEventStream(
      samplingPeriod: SensorInterval.uiInterval,
    ).listen(
      (AccelerometerEvent event) {
        _latestEvent = event;
      },
      onError: (Object e) => _abortMeasurement('Błąd akcelerometru: $e'),
    );

    setState(() {
      measuringStatus = 'Uruchamianie akcelerometru...';
    });

    final ready = await _waitForFirstEvent();
    if (!mounted || !isMeasuring) {
      _stopAccelerometer();
      return;
    }
    if (!ready) {
      _abortMeasurement('Brak odczytów z akcelerometru.');
      return;
    }

    // 3*10 sekund
    final samples = <AccelSample>[];
    for (int i = 0; i < kSamplesPerMeasurement; i++) {
      if (i > 0) {
        for (int s = kSampleIntervalSeconds; s > 0; s--) {
          if (!mounted || !isMeasuring) {
            _stopAccelerometer();
            return;
          }
          setState(() {
            measuringStatus =
                'Odczyt $i/$kSamplesPerMeasurement wykonany. Następny za $s s';
            measuringProgress = i / kSamplesPerMeasurement;
          });
          await Future.delayed(const Duration(seconds: 1));
        }
      }

      if (!mounted || !isMeasuring) {
        _stopAccelerometer();
        return;
      }

      final e = _latestEvent;
      if (e == null) {
        _abortMeasurement('Utracono odczyty z akcelerometru.');
        return;
      }
      samples.add(AccelSample(e.x, e.y, e.z));
      setState(() {
        measuringStatus =
            'Wykonano odczyt ${i + 1}/$kSamplesPerMeasurement';
        measuringProgress = (i + 1) / kSamplesPerMeasurement;
      });
    }

    _stopAccelerometer();
    if (!mounted) return;
    await _finishMeasurement(location, samples);
  }

  Future<void> _finishMeasurement(
      LatLng location, List<AccelSample> samples) async {
    final measurement = MapMeasurement(
      location: location,
      timestamp: DateTime.now(),
      samples: List.of(samples),
    );

    setState(() {
      isMeasuring = false;
      pendingMeasurement = measurement;
    });

    // wynik
    final save = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Wynik pomiaru'),
        content: Text(
          'Średnia z ${measurement.samples.length} odczytów (m/s²):\n\n'
          'X: ${_f(measurement.statsX.mean)}\n'
          'Y: ${_f(measurement.statsY.mean)}\n'
          'Z: ${_f(measurement.statsZ.mean)}\n'
          '|a|: ${_f(measurement.statsTotal.mean)}\n\n'
          'Czy zapisać pomiar?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Nie'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Zapisz'),
          ),
        ],
      ),
    );

    if (!mounted) return;
    if (save == true) saveMeasurement();
  }

  // zapis
  void saveMeasurement() {
    final m = pendingMeasurement;
    if (m == null) {
      _showMessage('Najpierw wykonaj pomiar.');
      return;
    }
    setState(() {
      measurements.add(m);
      pendingMeasurement = null;
    });
    _showMessage('Zapisano pomiar! Łącznie w pamięci: ${measurements.length}');
  }

  //reset pomiaru
  void resetMeasurement() {
    if (pendingMeasurement == null) {
      _showMessage('Brak niezapisanego pomiaru.');
      return;
    }
    setState(() {
      pendingMeasurement = null;
    });
    _showMessage('Zresetowano ostatni niezapisany pomiar.');
  }

// wyniki

  void _openResults() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => ResultsPage(
          measurements: List.unmodifiable(measurements),
          baseMap: baseMap,
          bdotLayer: bdotLayer,
        ),
      ),
    );
  }

//eksport pliku
  Future<void> exportMeasurements() async {
    if (measurements.isEmpty) {
      _showMessage('Brak zapisanych pomiarów do eksportu.');
      return;
    }

    final geoJson = {
      "type": "FeatureCollection",
      "features": [
        for (int i = 0; i < measurements.length; i++)
          {
            "type": "Feature",
            "geometry": {
              "type": "Point",
              "coordinates": [
                measurements[i].location.longitude,
                measurements[i].location.latitude,
              ],
            },
            "properties": {
              "measurement_no": i + 1,
              "timestamp": measurements[i].timestamp.toIso8601String(),
              "samples_count": measurements[i].samples.length,
              "mean_x": measurements[i].statsX.mean,
              "mean_y": measurements[i].statsY.mean,
              "mean_z": measurements[i].statsZ.mean,
              "mean_total": measurements[i].statsTotal.mean,
              "max_total": measurements[i].statsTotal.max,
              "min_total": measurements[i].statsTotal.min,
            },
          },
      ],
    };

    try {
      final directory = await getApplicationDocumentsDirectory();
      final timestampStr = DateTime.now()
          .toIso8601String()
          .replaceAll(RegExp(r'[^0-9T]'), '-');
      final file =
          File('${directory.path}/geograv_pomiary_$timestampStr.geojson');
      await file.writeAsString(jsonEncode(geoJson));

      final result = await SharePlus.instance.share(
        ShareParams(
          title: 'Eksport pomiarów GeoGrav',
          text: 'Eksport pomiarów GeoGrav (GeoJSON)',
          files: [XFile(file.path, mimeType: 'application/geo+json')],
        ),
      );

      if (!mounted) return;

      if (result.status == ShareResultStatus.dismissed) {
        _showMessage('Eksport anulowany.');
        return;
      }

      // czyszczenie pamieci po eksporcie
      setState(() {
        measurements.clear();
      });
      _showMessage('Wyeksportowano pomiary. Pamięć aplikacji wyczyszczona.');
    } catch (e) {
      _showMessage('Błąd eksportu: $e');
    }
  }

  //interface

  Widget _barButton({
    required IconData icon,
    required String label,
    required VoidCallback? onPressed,
  }) {
    final enabled = onPressed != null;
    return Tooltip(
      message: label,
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon,
                  size: 32, color: enabled ? kMainGreen : Colors.grey.shade400),
              const SizedBox(height: 2),
              Text(
                label,
                style: TextStyle(
                  fontSize: 11,
                  color: enabled ? Colors.black87 : Colors.grey.shade400,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _topPanel() {
    if (isMeasuring) {
      return Card(
        color: Colors.white.withValues(alpha: 0.95),
        elevation: 4,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Wykonywanie pomiaru...',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
              ),
              const SizedBox(height: 8),
              Text(measuringStatus),
              const SizedBox(height: 4),
              const Text(
                'Trzymaj telefon nieruchomo',
                style: TextStyle(fontSize: 12),
              ),
              const SizedBox(height: 8),
              LinearProgressIndicator(
                value: measuringProgress == 0 ? null : measuringProgress,
                color: kMainGreen,
              ),
            ],
          ),
        ),
      );
    }

    final m = pendingMeasurement;
    if (m != null) {
      return Card(
        color: Colors.white.withValues(alpha: 0.95),
        elevation: 4,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Wynik pomiaru (niezapisany)',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
              ),
              const SizedBox(height: 8),
              Text(
                'X: ${_f(m.statsX.mean)}   Y: ${_f(m.statsY.mean)}   Z: ${_f(m.statsZ.mean)}',
              ),
              Text(
                '|a|: ${_f(m.statsTotal.mean)} m/s²',
                style: const TextStyle(color: kMainGreen),
              ),
              const SizedBox(height: 4),
              const Text(
                'Użyj „Zapisz" lub „Resetuj"',
                style: TextStyle(fontSize: 12),
              ),
            ],
          ),
        ),
      );
    }

    return const SizedBox.shrink();
  }

  @override
  Widget build(BuildContext context) {
    final hasPending = pendingMeasurement != null && !isMeasuring;

    return Scaffold(
      appBar: AppBar(
        title: const Text('GeoGrav'),
        backgroundColor: kMainGreen,
        foregroundColor: Colors.white,
        actions: [
          // Wybór podkładu: BDOT10k (WMS), OSM, ortofotomapa
          PopupMenuButton<BaseMap>(
            icon: const Icon(Icons.layers),
            tooltip: 'Mapa podkładowa',
            onSelected: (value) {
              setState(() {
                baseMap = value;
              });
              if (value == BaseMap.bdot && bdotLayer == null) {
                _loadBdotLayer();
              }
            },
            itemBuilder: (context) => [
              for (final b in BaseMap.values)
                CheckedPopupMenuItem<BaseMap>(
                  value: b,
                  checked: b == baseMap,
                  child: Text(baseMapName(b)),
                ),
            ],
          ),
          PopupMenuButton<String>(
            icon: const Icon(Icons.account_circle),
            tooltip: 'Menu',
            onSelected: (value) {
              if (value == 'logout') {
                isMeasuring = false;
                _stopAccelerometer();
                Navigator.pushAndRemoveUntil(
                  context,
                  MaterialPageRoute(builder: (context) => const LoginPage()),
                  (route) => false,
                );
              }
            },
            itemBuilder: (context) => const [
              PopupMenuItem<String>(
                value: 'logout',
                child: Row(
                  children: [
                    Icon(Icons.logout),
                    SizedBox(width: 12),
                    Text('Wyloguj'),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: Stack(
        children: [
          FlutterMap(
            mapController: mapController,
            options: const MapOptions(
              initialCenter: LatLng(52.237049, 21.017532), // Warszawa
              initialZoom: 14.0,
              minZoom: 5,
              maxZoom: 19,
            ),
            children: [
              buildBaseLayer(baseMap, bdotLayer),
              MarkerLayer(
                markers: [
                  // zapisane pomiary
                  ...measurements.map((m) => Marker(
                        point: m.location,
                        width: 30,
                        height: 30,
                        child: const Icon(Icons.fiber_manual_record,
                            color: Colors.blue, size: 25),
                      )),
                  // ostatni, niezapisany pomiar
                  if (pendingMeasurement != null)
                    Marker(
                      point: pendingMeasurement!.location,
                      width: 40,
                      height: 40,
                      child: const Icon(Icons.location_pin,
                          color: Colors.red, size: 40),
                    ),
                ],
              ),
              RichAttributionWidget(
                attributions: [baseMapAttribution(baseMap, bdotLayer)],
              ),
            ],
          ),

          // panel wynikowy/postep pomiaru
          Positioned(
            top: 16,
            left: 16,
            right: 16,
            child: _topPanel(),
          ),

          // zoom
          Positioned(
            right: 15,
            bottom: 56,
            child: Column(
              children: [
                FloatingActionButton(
                  heroTag: 'zoom_in',
                  mini: true,
                  backgroundColor: kMainGreen,
                  foregroundColor: Colors.white,
                  onPressed: () {
                    mapController.move(
                      mapController.camera.center,
                      mapController.camera.zoom + 1,
                    );
                  },
                  child: const Icon(Icons.add),
                ),
                const SizedBox(height: 8),
                FloatingActionButton(
                  heroTag: 'zoom_out',
                  mini: true,
                  backgroundColor: kMainGreen,
                  foregroundColor: Colors.white,
                  onPressed: () {
                    mapController.move(
                      mapController.camera.center,
                      mapController.camera.zoom - 1,
                    );
                  },
                  child: const Icon(Icons.remove),
                ),
              ],
            ),
          ),
        ],
      ),

      // pasek ikon
      bottomNavigationBar: BottomAppBar(
        height: 72,
        color: kLightGreen,
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            _barButton(
              icon: Icons.play_arrow,
              label: 'Pomiar',
              onPressed: isMeasuring ? null : startMeasurement,
            ),
            // aktywnosc zapisz/reset po wykonaniu pomiaru
            _barButton(
              icon: Icons.save,
              label: 'Zapisz',
              onPressed: hasPending ? saveMeasurement : null,
            ),
            _barButton(
              icon: Icons.refresh,
              label: 'Resetuj',
              onPressed: hasPending ? resetMeasurement : null,
            ),
            _barButton(
              icon: Icons.analytics,
              label: 'Wyniki',
              onPressed: isMeasuring ? null : _openResults,
            ),
            _barButton(
              icon: Icons.share,
              label: 'Eksportuj',
              onPressed: isMeasuring ? null : exportMeasurements,
            ),
          ],
        ),
      ),
    );
  }
}
