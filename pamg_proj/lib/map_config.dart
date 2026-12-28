import 'package:http/http.dart' as http;
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';

const Color kMainGreen = Color(0xFF2C5E3B);
const Color kLightGreen = Color(0xFFE3F1E5);
const String kUserAgentPackage = 'com.example.pamg_proj';

const String kBdotWmsUrl =
    'https://mapy.geoportal.gov.pl/wss/service/pub/guest/kompozycja_BDOT10k_WMS/MapServer/WMSServer';
const String kOrtoWmsUrl =
    'https://mapy.geoportal.gov.pl/wss/service/PZGIK/ORTO/WMS/StandardResolution';

const String kBdotLayerOverride = '';

enum BaseMap { bdot, osm, orto }

String baseMapName(BaseMap b) => switch (b) {
      BaseMap.bdot => 'BDOT10k',
      BaseMap.osm => 'OpenStreetMap',
      BaseMap.orto => 'Ortofotomapa',
    };

Future<String?> fetchBdotLayerName() async {
  if (kBdotLayerOverride.isNotEmpty) return kBdotLayerOverride;

  try {
    final uri = Uri.parse(
      '$kBdotWmsUrl?SERVICE=WMS&VERSION=1.3.0&REQUEST=GetCapabilities',
    );
    final response = await http.get(uri).timeout(const Duration(seconds: 8));
    if (response.statusCode != 200) return null;

    final xml = response.body;
    final capStart = xml.indexOf('<Capability');
    final capEnd = xml.indexOf('</Capability>');
    if (capStart < 0 || capEnd <= capStart) return null;

    final capabilityXml = xml.substring(capStart, capEnd);
    final layerBlocks = RegExp(
      r'<Layer\b[^>]*>([\s\S]*?)</Layer>',
      caseSensitive: false,
    ).allMatches(capabilityXml);

    final names = <String>[];
    for (final match in layerBlocks) {
      final block = match.group(1) ?? '';
      final nameMatch = RegExp(
        r'<Name>\s*([^<]+?)\s*</Name>',
        caseSensitive: false,
      ).firstMatch(block);
      if (nameMatch == null) continue;

      final name = nameMatch.group(1)!.trim();
      final lower = name.toLowerCase();
      if (name.isEmpty || lower == 'default' || lower == 'wms') continue;
      if (!names.contains(name)) names.add(name);
    }

    if (names.isEmpty) return null;
    // debugPrint('BDOT warstwy: $names');
    return names.join(',');
  } catch (e) {
    // debugPrint('BDOT GetCapabilities error: $e');
    return null;
  }
}


class _WmsTileProvider extends NetworkTileProvider {
  _WmsTileProvider({
    required this.baseUrl,
    required this.layers,
    required this.format,
  });

  final String baseUrl;
  final String layers;
  final String format;

  @override
  String getTileUrl(TileCoordinates coordinates, TileLayer options) {
    final n = pow(2, coordinates.z).toDouble();

    double lon(num x) => x / n * 360 - 180;
    double lat(num y) {
      final t = pi * (1 - 2 * y / n);
      return atan((exp(t) - exp(-t)) / 2) * 180 / pi;
    }

    final west = lon(coordinates.x);
    final east = lon(coordinates.x + 1);
    final north = lat(coordinates.y);
    final south = lat(coordinates.y + 1);

    final cleanUrl = baseUrl.split('?').first;
    return '$cleanUrl?SERVICE=WMS&VERSION=1.3.0&REQUEST=GetMap'
        '&LAYERS=${Uri.encodeQueryComponent(layers)}&STYLES=&CRS=CRS:84'
        '&BBOX=$west,$south,$east,$north&WIDTH=256&HEIGHT=256'
        '&FORMAT=${Uri.encodeQueryComponent(format)}&TRANSPARENT=FALSE';
  }
}

bool _usesOsm(BaseMap baseMap, String? bdotLayer) =>
    baseMap == BaseMap.osm || (baseMap == BaseMap.bdot && bdotLayer == null);

TileLayer buildBaseLayer(BaseMap baseMap, String? bdotLayer) {
  // debugPrint('MAPA -> wybrano: $baseMap, bdotLayer: $bdotLayer');
  final key = ValueKey('${baseMap.name}-${bdotLayer ?? 'none'}');

  if (_usesOsm(baseMap, bdotLayer)) {
    return TileLayer(
      key: key,
      urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
      userAgentPackageName: kUserAgentPackage,
      maxZoom: 19,
    );
  }

  final isOrto = baseMap == BaseMap.orto;
  final provider = _WmsTileProvider(
    baseUrl: isOrto ? kOrtoWmsUrl : kBdotWmsUrl,
    layers: isOrto ? 'Raster' : bdotLayer!,
    format: isOrto ? 'image/jpeg' : 'image/png',
  );

  return TileLayer(
    key: key,
    tileProvider: provider,
    userAgentPackageName: kUserAgentPackage,
    maxZoom: isOrto ? 19 : 18,
    errorTileCallback: (tile, error, stackTrace) {
      // debugPrint('WMS error (${baseMap.name}) ${tile.coordinates}: $error');
    },
  );
}

TextSourceAttribution baseMapAttribution(BaseMap baseMap, String? bdotLayer) {
  if (_usesOsm(baseMap, bdotLayer)) {
    return const TextSourceAttribution('© OpenStreetMap contributors');
  }
  return TextSourceAttribution(
    baseMap == BaseMap.orto
        ? 'geoportal.gov.pl (ortofotomapa)'
        : 'geoportal.gov.pl (BDOT10k)',
  );
}
