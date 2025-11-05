import 'package:flutter/services.dart';

class LightService {
  static const _lightChannel = EventChannel('lightSensor');

  static void listenToLight(void Function(double) onData) {
    _lightChannel.receiveBroadcastStream().listen((event) {
      final double luxValue = event as double;
      onData(luxValue);
    });
  }
}