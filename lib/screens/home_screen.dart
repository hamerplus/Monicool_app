import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:geocoding/geocoding.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:monicool_app/screens/login_screen.dart';
import 'dart:async';
import 'dart:math' as math;
import 'package:permission_handler/permission_handler.dart';
import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:record/record.dart';
import 'package:path_provider/path_provider.dart';
import 'package:audioplayers/audioplayers.dart' as ap;
import 'package:http_parser/http_parser.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen>
    with SingleTickerProviderStateMixin {
  // ==========================
  // VARIABLES DE TEMA Y ESTADO
  // ==========================
  bool _isDark = false;
  bool _isRecording = false;

  // ==========================
  // AUDIOPLAYER Y REPRODUCCIÓN
  // ==========================
  final ap.AudioPlayer _audioPlayer = ap.AudioPlayer();
  String? _currentlyPlayingAsset;
  bool _isPlayingAudio = false;
  late AnimationController _rotationController;

  // Mini-player variables
  bool _showMiniPlayer = false; // muestra u oculta la subventana
  bool _minimized = false; // indica si está minimizada
  Duration _duration = Duration.zero;
  Duration _position = Duration.zero;
  StreamSubscription<Duration>? _posSub;
  StreamSubscription<Duration>? _durSub;
  StreamSubscription<ap.PlayerState>? _stateSub;

  // ==========================
  //Grabador de audio
  // ==========================

  final _recorder = AudioRecorder();

  Future<void> startRecording() async {
    final hasPermission = await _recorder.hasPermission();
    if (!hasPermission) {
      throw Exception('Permiso de micrófono denegado');
    }

    // Nombre del archivo
    final path = 'audio_sample.wav';

    // Iniciar grabación con configuración compatible con ACRCloud
    await _recorder.start(
      const RecordConfig(
        encoder: AudioEncoder.wav, // WAV = formato sin compresión
        bitRate: 128000,
        sampleRate: 44100,
      ),
      path: path,
    );

    setState(() => _isRecording = true);
  }

  Future<String?> stopRecording() async {
    final path = await _recorder.stop();
    setState(() => _isRecording = false);
    return path; // Devuelve la ruta del archivo grabado (ej. audio_sample.wav)
  }

  // ==========================
  // UBICACIÓN / MAPA
  // ==========================
  Position? _currentPosition;
  String? _currentAddress;
  bool _locationAvailable = true;

  // ==========================
  // BUSCADOR DE CANCIONES
  // ==========================
  final TextEditingController _searchCtrl = TextEditingController();
  List<String> _filteredTracks = [];

  // ==========================
  // LISTA DE CANCIONES
  // ==========================
  final Map<String, Map<String, String>> _tracks = {
    'Bolerito': {
      'image': 'assets/img/bolerito.jpeg',
      'audio': 'audio/Bolerito.mp3',
    },
    'El Triste': {
      'image': 'assets/img/eltriste.jpeg',
      'audio': 'audio/ElTriste.mp3',
    },
    'Una Cerveza': {
      'image': 'assets/img/unacerveza.jpeg',
      'audio': 'audio/UnaCerveza.mp3',
    },
  };

  @override
  void initState() {
    _rotationController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 10),
    )..repeat();

    super.initState();
    _initLocation();
    _isDark = _defaultDarkByHour();

    // inicializamos canciones filtradas
    _filteredTracks = _tracks.keys.toList();

    // escuchamos posición/duración del audio
    _posSub = _audioPlayer.onPositionChanged.listen((p) {
      setState(() => _position = p);
    });
    _durSub = _audioPlayer.onDurationChanged.listen((d) {
      setState(() => _duration = d);
    });
    _stateSub = _audioPlayer.onPlayerStateChanged.listen((state) {
      setState(() {
        _isPlayingAudio = state == ap.PlayerState.playing;
      });
    });
  }

  @override
  void dispose() {
    _posSub?.cancel();
    _durSub?.cancel();
    _stateSub?.cancel();
    _audioPlayer.dispose();
    _searchCtrl.dispose();
    super.dispose();
    _rotationController.dispose();
  }

  // ==========================
  // CONFIGURACIÓN DE TEMA
  // ==========================
  bool _defaultDarkByHour() {
    final h = DateTime.now().hour;
    return (h < 6 || h >= 18);
  }

  // ==========================
  // UBICACIÓN DEL USUARIO
  // ==========================
  Future<void> _initLocation() async {
    if (kIsWeb) {
      try {
        Position p = await Geolocator.getCurrentPosition();
        setState(() => _currentPosition = p);
        await _resolveAddress();
      } catch (e) {
        _locationAvailable = false;
      }
      return;
    }

    try {
      LocationPermission perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied)
        perm = await Geolocator.requestPermission();
      if (perm == LocationPermission.denied ||
          perm == LocationPermission.deniedForever) {
        _locationAvailable = false;
        return;
      }
      Position p = await Geolocator.getCurrentPosition();
      setState(() => _currentPosition = p);
      await _resolveAddress();
    } catch (e) {
      _locationAvailable = false;
    }
  }

  Future<void> _resolveAddress() async {
    if (_currentPosition == null) return;
    try {
      final places = await placemarkFromCoordinates(
        _currentPosition!.latitude,
        _currentPosition!.longitude,
      );
      if (places.isNotEmpty) {
        final pl = places.first;
        setState(
            () => _currentAddress = '${pl.street ?? ''}, ${pl.locality ?? ''}');
      }
    } catch (_) {}
  }

  // ==========================
  // GRABACIÓN SIMULADA
  // ==========================
  Future<void> _identifySong(String filePath) async {
    const String host = 'identify-us-west-2.acrcloud.com';
    const String accessKey = 'f6d65e0403ffebfdbb6a59ed569653a3';
    const String accessSecret = 'GmnNi65qxympPwcZcoztY1EWaigjrHvu7lc5GlfJ';
    const String endpoint = '/v1/identify';
    const String dataType = 'audio';
    const String signatureVersion = '1';

    try {
      final audioFile = File(filePath);

      if (!await audioFile.exists()) {
        throw Exception('El archivo de audio no existe en la ruta: $filePath');
      }

      // 🔹 Leer audio
      final fileBytes = await audioFile.readAsBytes();
      final int timestamp = DateTime.now().millisecondsSinceEpoch ~/ 1000;

      // 🔹 Construir stringToSign
      final String stringToSign =
          'POST\n$endpoint\n$accessKey\n$dataType\n$signatureVersion\n$timestamp';

      // 🔹 Generar HMAC-SHA1
      final key = utf8.encode(accessSecret);
      final msg = utf8.encode(stringToSign);
      final hmacSha1 = Hmac(sha1, key);
      final digest = hmacSha1.convert(msg);

      // 🔹 Convertir firma a base64
      final signature = base64Encode(digest.bytes);

      // 🔹 Crear request multipart
      final uri = Uri.parse('https://$host$endpoint');
      final request = http.MultipartRequest('POST', uri)
        ..fields['access_key'] = accessKey
        ..fields['data_type'] = dataType
        ..fields['signature_version'] = signatureVersion
        ..fields['signature'] = signature
        ..fields['sample_bytes'] = fileBytes.length.toString()
        ..fields['timestamp'] = timestamp.toString()
        ..files.add(
          http.MultipartFile.fromBytes(
            'sample',
            fileBytes,
            filename: p.basename(filePath),
            contentType: MediaType('audio', 'wav'),
          ),
        );

      // 🔹 Enviar solicitud
      final response = await request.send();
      final responseBody = await response.stream.bytesToString();
      final data = jsonDecode(responseBody);

      // 🔹 Analizar respuesta
      final status = data['status'];
      if (status != null &&
          (status['code'] == 0 || status['msg'] == 'Success')) {
        final track = data['metadata']['music'][0];
        final title = track['title'] ?? 'Desconocido';
        final artist = (track['artists'] != null && track['artists'].isNotEmpty)
            ? track['artists'][0]['name']
            : 'Desconocido';

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text("🎵 $title — $artist")),
          );
        }
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text("No se pudo reconocer la canción 😞")),
          );
        }
      }
    } catch (e) {
      print('Error al identificar la canción: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error al identificar: $e')),
        );
      }
    }
  }

  // ==========================
  // BUSCADOR DE CANCIONES
  // ==========================
  void _onSearchChanged(String query) {
    final q = query.toLowerCase();
    setState(() {
      _filteredTracks =
          _tracks.keys.where((k) => k.toLowerCase().contains(q)).toList();
    });
  }

  Widget _buildSearch() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: TextField(
        controller: _searchCtrl,
        onChanged: _onSearchChanged,
        decoration: InputDecoration(
          hintText: 'Buscar canción...',
          filled: true,
          fillColor: _isDark ? Colors.grey[850] : Colors.grey[200],
          prefixIcon: const Icon(Icons.search),
          border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(30),
              borderSide: BorderSide.none),
        ),
      ),
    );
  }

  // ==========================
  // REPRODUCCIÓN DE AUDIO
  // ==========================
  Future<void> _playAudio(String assetPath) async {
    try {
      if (_currentlyPlayingAsset == assetPath) {
        if (_isPlayingAudio) {
          await _audioPlayer.pause();
        } else {
          await _audioPlayer.resume();
        }
        setState(() {});
        return;
      }

      await _audioPlayer.stop();
      await _audioPlayer.setSourceAsset(assetPath);
      await _audioPlayer.resume();
      setState(() {
        _currentlyPlayingAsset = assetPath;
        _isPlayingAudio = true;
        _showMiniPlayer = true;
        _minimized = false;
      });
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error al reproducir la canción: $e')));
    }
  }

  // adelantar o retroceder
  Future<void> _seekTo(double seconds) async {
    final pos = Duration(milliseconds: (seconds * 1000).toInt());
    await _audioPlayer.seek(pos);
  }

  String _formatTime(Duration duration) {
    String twoDigits(int n) => n.toString().padLeft(2, '0');
    final minutes = twoDigits(duration.inMinutes.remainder(60));
    final seconds = twoDigits(duration.inSeconds.remainder(60));
    return "$minutes:$seconds";
  }

  void _toggleMinimize() => setState(() => _minimized = !_minimized);

  void _closeMiniPlayer() async {
    await _audioPlayer.stop();
    setState(() {
      _showMiniPlayer = false;
      _minimized = false;
      _currentlyPlayingAsset = null;
      _isPlayingAudio = false;
      _position = Duration.zero;
      _duration = Duration.zero;
    });
  }

  // ==========================
  // SECCIÓN DE LOGO Y MAPA
  // ==========================
  Widget _buildLogoSection() {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Container(
        width: double.infinity,
        margin: const EdgeInsets.symmetric(horizontal: 16),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.deepOrange, width: 2),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Image.asset(
            'assets/img/poster.png',
            fit: BoxFit.fitWidth,
            errorBuilder: (c, e, s) {
              return Container(
                height: 200,
                color: _isDark ? Colors.grey[800] : Colors.grey[200],
                alignment: Alignment.center,
                child: Text(
                  'Monicool',
                  style: TextStyle(
                      fontSize: 24,
                      color: _isDark ? Colors.white : Colors.black),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  // ==========================
  // BOTÓN DE MICRÓFONO
  // ==========================
  Widget _buildSensorsButtons() {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Center(
        child: InkWell(
          onTap: _toggleRecording,
          child: Stack(
            alignment: Alignment.center,
            children: [
              // 🔵 Ondas animadas (más coloridas)
              AnimatedContainer(
                duration: const Duration(milliseconds: 600),
                width: _isRecording ? 160 : 88,
                height: _isRecording ? 160 : 88,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: _isRecording
                        ? [
                            Colors.purple.withOpacity(0.4),
                            Colors.blueAccent.withOpacity(0.3),
                            Colors.cyan.withOpacity(0.2)
                          ]
                        : [
                            Colors.orangeAccent.withOpacity(0.2),
                            Colors.deepOrange.withOpacity(0.3)
                          ],
                  ),
                ),
              ),
              AnimatedContainer(
                duration: const Duration(milliseconds: 900),
                width: _isRecording ? 130 : 88,
                height: _isRecording ? 130 : 88,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: _isRecording
                        ? [
                            Colors.pinkAccent.withOpacity(0.5),
                            Colors.redAccent.withOpacity(0.3),
                            Colors.orange.withOpacity(0.2)
                          ]
                        : [
                            Colors.orange.withOpacity(0.4),
                            Colors.deepOrangeAccent.withOpacity(0.2)
                          ],
                  ),
                ),
              ),

              // 🎵 Logo central
              Container(
                width: 200,
                height: 200,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    colors: _isRecording
                        ? [Colors.pinkAccent, Colors.deepPurpleAccent]
                        : [Colors.deepOrange, Colors.orangeAccent],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.4),
                      blurRadius: 12,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: ClipOval(
                  child: Padding(
                    padding: const EdgeInsets.all(12.0),
                    child: Image.asset(
                      'assets/img/monicool.png',
                      fit: BoxFit.contain,
                    ),
                  ),
                ),
              ),
              // 🎶 Notas flotantes (más coloridas y vivas)
              if (_isRecording) ...[
                _buildFloatingNote(
                    Icons.music_note, -40, -80, Colors.blueAccent, 0),
                _buildFloatingNote(
                    Icons.music_note, 50, -100, const Color.fromARGB(255, 109, 54, 72), 800),
                _buildFloatingNote(
                    Icons.music_note, -60, -120, Colors.cyanAccent, 1500),
                _buildFloatingNote(
                    Icons.music_note, 20, -140, Colors.amberAccent, 2000),
              ],
            ],
          ),
        ),
      ),
    );
  }

  /// 🎵 Notas flotantes animadas
  Widget _buildFloatingNote(
      IconData icon, double startX, double endY, Color color, int delay) {
    return TweenAnimationBuilder(
      tween: Tween<double>(begin: 0, end: 1),
      duration: const Duration(seconds: 3),
      curve: Curves.easeOut,
      builder: (context, value, child) {
        return Positioned(
          top: 100 - (value * 150),
          left: 100 + startX + math.sin(value * 4) * 20,
          child: Opacity(
            opacity: 1 - value,
            child: Transform.rotate(
              angle: value * math.pi / 6,
              child: Icon(
                icon,
                color: color.withOpacity(0.9 - (value * 0.7)),
                size: 22 + (10 * value),
              ),
            ),
          ),
        );
      },
    );
  }

  // ==========================
  // LISTA DE CANCIONES
  // ==========================
  Widget _songTile(String title) {
    final img = _tracks[title]?['image'] ?? 'assets/img/Logo.png';
    final audio = _tracks[title]?['audio'];
    final isThisPlaying =
        (audio != null && _currentlyPlayingAsset == audio && _isPlayingAudio);

    return Card(
      color: _isDark ? Colors.grey[850] : Colors.white,
      margin: const EdgeInsets.symmetric(vertical: 6, horizontal: 12),
      child: ListTile(
        leading: ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: Image.asset(
            img,
            width: 48,
            height: 48,
            fit: BoxFit.cover,
            errorBuilder: (c, e, s) => Container(
              width: 48,
              height: 48,
              color: Colors.deepPurple[100],
              alignment: Alignment.center,
              child: const Icon(Icons.music_note),
            ),
          ),
        ),
        title: Text(title,
            style: TextStyle(color: _isDark ? Colors.white : Colors.black)),
        trailing: IconButton(
          icon: Icon(
            isThisPlaying ? Icons.pause_circle : Icons.play_circle_outline,
            size: 30,
            color: Colors.deepOrange,
          ),
          onPressed: audio == null ? null : () => _playAudio(audio),
        ),
      ),
    );
  }

  Widget _buildSongsList() {
    if (_filteredTracks.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(20),
        child: Text("Canción no encontrada",
            style: TextStyle(color: Colors.grey, fontSize: 16)),
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8.0, vertical: 12),
      child: Column(
        children: _filteredTracks.map((t) => _songTile(t)).toList(),
      ),
    );
  }

  // ==========================
  // MAPA DE UBICACIÓN
  // ==========================
  Widget _buildMapSection() {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Container(
        height: 280,
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(8)),
        child: _currentPosition == null
            ? Center(
                child: Text(
                    _locationAvailable
                        ? 'Obteniendo ubicación...'
                        : 'Ubicación no disponible',
                    style: TextStyle(
                        color: _isDark ? Colors.white70 : Colors.black54)))
            : FlutterMap(
                options: MapOptions(
                  center: LatLng(
                      _currentPosition!.latitude, _currentPosition!.longitude),
                  zoom: 15,
                ),
                children: [
                  TileLayer(
                      urlTemplate:
                          'https://tile.openstreetmap.org/{z}/{x}/{y}.png'),
                  MarkerLayer(markers: [
                    Marker(
                      point: LatLng(_currentPosition!.latitude,
                          _currentPosition!.longitude),
                      width: 40,
                      height: 40,
                      builder: (ctx) => const Icon(Icons.location_on,
                          color: Colors.red, size: 40),
                    ),
                  ]),
                ],
              ),
      ),
    );
  }

  // ==========================
  // MINI-PLAYER DE MÚSICA
  // ==========================
  Widget _buildMiniPlayer() {
    final title = _tracks.entries
        .firstWhere(
          (e) => e.value['audio'] == _currentlyPlayingAsset,
          orElse: () =>
              MapEntry('Reproduciendo', {'image': 'assets/img/Logo.png'}),
        )
        .key;
    final img = _tracks[title]?['image'] ?? 'assets/img/Logo.png';

    final progress = _duration.inMilliseconds > 0
        ? _position.inMilliseconds / _duration.inMilliseconds
        : 0.0;

    return Material(
      elevation: 12,
      borderRadius: BorderRadius.circular(12),
      color: _isDark ? Colors.grey[900] : Colors.white,
      child: Padding(
        padding: const EdgeInsets.all(10.0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                // 💿 Imagen circular giratoria
                RotationTransition(
                  turns: _rotationController,
                  child: Container(
                    width: 60,
                    height: 60,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: const RadialGradient(
                        colors: [Colors.grey, Colors.black],
                        radius: 0.9,
                      ),
                      image: DecorationImage(
                        image: AssetImage(img),
                        fit: BoxFit.cover,
                      ),
                    ),
                    child: Center(
                      child: Container(
                        width: 14,
                        height: 14,
                        decoration: const BoxDecoration(
                          color: Colors.black87,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                  ),
                ),

                const SizedBox(width: 10),

                // 🔤 Nombre y barra
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: _isDark ? Colors.white : Colors.black,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            _formatTime(_position),
                            style: const TextStyle(
                                fontSize: 11, color: Colors.grey),
                          ),
                          Expanded(
                            child: Slider(
                              value: progress.isNaN ? 0 : progress,
                              onChanged: (value) {
                                final newPos = _duration * value;
                                _audioPlayer.seek(newPos);
                              },
                              activeColor: Colors.deepOrange,
                              inactiveColor: Colors.grey[400],
                            ),
                          ),
                          Text(
                            _formatTime(_duration),
                            style: const TextStyle(
                                fontSize: 11, color: Colors.grey),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                IconButton(
                  icon: Icon(
                    _isPlayingAudio ? Icons.pause_circle : Icons.play_circle,
                    size: 34,
                    color: Colors.deepOrange,
                  ),
                  onPressed: () => _playAudio(_currentlyPlayingAsset!),
                ),
                IconButton(
                  icon: const Icon(Icons.minimize, color: Colors.grey),
                  onPressed: _toggleMinimize,
                ),
                IconButton(
                  icon: const Icon(Icons.close, color: Colors.grey),
                  onPressed: _closeMiniPlayer,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMiniCircle() {
    final title = _tracks.entries
        .firstWhere(
          (e) => e.value['audio'] == _currentlyPlayingAsset,
          orElse: () => MapEntry('', {'image': 'assets/img/Logo.png'}),
        )
        .key;
    final img = _tracks[title]?['image'] ?? 'assets/img/Logo.png';

    return GestureDetector(
      onTap: () => setState(() => _minimized = false),
      child: RotationTransition(
        turns: _rotationController,
        child: Container(
          width: 70,
          height: 70,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: const RadialGradient(
              colors: [Colors.grey, Colors.black],
              radius: 0.9,
            ),
            image: DecorationImage(
              image: AssetImage(img),
              fit: BoxFit.cover,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.5),
                blurRadius: 8,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Center(
            child: Container(
              width: 16,
              height: 16,
              decoration: const BoxDecoration(
                color: Colors.black87,
                shape: BoxShape.circle,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _toggleRecording() async {
    if (_isRecording) {
      final path = await stopRecording();
      if (path != null) {
        await _identifySong(path); // Llama a ACRCloud
      }
    } else {
      await startRecording();
    }
  }

  // ==========================
  // CONSTRUCCIÓN DE LA PANTALLA
  // ==========================
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _isDark ? Colors.black : Colors.white,
      appBar: AppBar(
        title: Image.asset('assets/img/Monicool_logo.png', height: 60),
        centerTitle: false,
        backgroundColor: Colors.deepOrange,
        actions: [
          Switch(
            value: _isDark,
            onChanged: (v) => setState(() => _isDark = v),
            activeColor: Colors.white,
          ),
          IconButton(
              icon: const Icon(Icons.exit_to_app, color: Colors.white),
              onPressed: () {
                Navigator.pushReplacement(context,
                    MaterialPageRoute(builder: (_) => const LoginScreen()));
              })
        ],
      ),
      body: Stack(
        children: [
          SingleChildScrollView(
            child: Column(
              children: [
                _buildLogoSection(),
                _buildSearch(),
                _buildSensorsButtons(),
                _buildSongsList(),
                _buildMapSection(),
              ],
            ),
          ),
          // mini-player sobre el contenido
          if (_showMiniPlayer)
            Positioned(
              left: 12,
              right: 12,
              bottom: _minimized ? 24 : 12,
              child: _minimized ? _buildMiniCircle() : _buildMiniPlayer(),
            ),
        ],
      ),
    );
  }
}
