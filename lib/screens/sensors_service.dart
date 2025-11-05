import 'package:sensors_plus/sensors_plus.dart';

class SensorsService {
  static Stream<AccelerometerEvent> get accelerometer => accelerometerEvents;
  static Stream<GyroscopeEvent> get gyroscope => gyroscopeEvents;
  static Stream<MagnetometerEvent> get magnetometer => magnetometerEvents;
}