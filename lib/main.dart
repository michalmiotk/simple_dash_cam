import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:camera/camera.dart';
import 'package:path_provider/path_provider.dart';
import 'package:video_player/video_player.dart';
import 'dart:typed_data';
import 'package:video_thumbnail/video_thumbnail.dart' as thumb;

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final cameras = await availableCameras();
  runApp(MyApp(cameras: cameras));
}

class MyApp extends StatelessWidget {
  final List<CameraDescription> cameras;
  const MyApp({super.key, required this.cameras});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      home: CameraScreen(cameras: cameras),
    );
  }
}

class CameraScreen extends StatefulWidget {
  final List<CameraDescription> cameras;
  const CameraScreen({super.key, required this.cameras});

  @override
  State<CameraScreen> createState() => _CameraScreenState();
}

class _CameraScreenState extends State<CameraScreen> {
  CameraController? _controller;
  Timer? _timer;
  bool _isRecording = false;
  List<FileSystemEntity> _files = [];
  Map<String, Uint8List?> _thumbnails = {};

  @override
  void initState() {
    super.initState();
    _initCamera();
    _loadFiles();
  }

  Future<void> _generateThumbnail(String videoPath) async {
    final Uint8List? thumbData = await thumb.VideoThumbnail.thumbnailData(
      video: videoPath,
      imageFormat: thumb.ImageFormat.JPEG,
      maxWidth: 128, // szerokość miniatury
      quality: 25,
    );
    setState(() {
      _thumbnails[videoPath] = thumbData;
    });
  }

  Future<void> _initCamera() async {
    _controller = CameraController(widget.cameras.first, ResolutionPreset.medium);
    await _controller!.initialize();
    setState(() {});
  }

  Future<String> _getFilePath() async {
    final dir = await getApplicationDocumentsDirectory();
    final fileName = "supercam_${DateTime.now().millisecondsSinceEpoch}.mp4";
    return "${dir.path}/$fileName";
  }

  Future<void> _startRecording() async {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text("Nagrywanie metoda")),
    );
    if (_controller == null || _controller!.value.isRecordingVideo) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Exit")),
      );
      return;
    }

    await _controller!.startVideoRecording();

    _isRecording = true;
    ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("recording started")),
    );

    // co 5 minut zapis nowego pliku
    _timer = Timer.periodic(const Duration(minutes: 1), (timer) async {
      await _stopRecording();
      await _startRecording();
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Stworzono nowy plik")),
      );
    });
  }

  Future<void> _stopRecording() async {
    ScaffoldMessenger.of(context).showSnackBar(
       const SnackBar(content: Text("stop called")),
    );
    if (_controller == null || !_controller!.value.isRecordingVideo) return;
    _isRecording = false;
    _timer?.cancel();

    _loadFiles();

    
    final XFile tempFile = await _controller!.stopVideoRecording();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text("coping started: ${tempFile.path}")),
    );
    final dir = await getApplicationDocumentsDirectory();
    final newPath = "${dir.path}/supercam_${DateTime.now().millisecondsSinceEpoch}.mp4";

    // zamiast kopiować możesz przenieść (rename)
    await File(tempFile.path).rename(newPath);
    ScaffoldMessenger.of(context).showSnackBar(
       const SnackBar(content: Text("coping ended")),
    );
    _loadFiles();
  }

  void _loadFiles() async {
    final dir = await getApplicationDocumentsDirectory();
    final files = dir.listSync().where((f) => f.path.endsWith(".mp4")).toList();

    setState(() {
      _files = files;
    });

    // wygeneruj miniatury dla wszystkich plików
    for (var file in files) {
      _generateThumbnail(file.path);
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_controller == null || !_controller!.value.isInitialized) {
      return const Center(child: CircularProgressIndicator());
    }
    return Scaffold(
      appBar: AppBar(title: const Text("SuperCam")),
      body: Column(
        children: [
          Expanded(
            flex: 2,
            child: CameraPreview(_controller!),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              ElevatedButton(
                onPressed: _startRecording,
                child: const Text("Start"),
                style: ElevatedButton.styleFrom(
                  backgroundColor: _isRecording ? Colors.red : Colors.green,
                ),
              ),
              const SizedBox(width: 20),
              ElevatedButton(
                onPressed: _isRecording ? _stopRecording : null,
                child: const Text("Pause"),
              ),
            ],
          ),
          Expanded(
            flex: 1,
            child: ListView.builder(
              itemCount: _files.length,
              itemBuilder: (context, index) {
                final file = _files[index];
                return ListTile(
                  title: Text(file.path.split("/").last),
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => VideoPlayerScreen(file: File(file.path)),
                      ),
                    );
                  },
                );
              },
            ),
          ),
          Expanded(
              flex: 1,
              child: GridView.builder(
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 3,
                  crossAxisSpacing: 4,
                  mainAxisSpacing: 4,
                ),
                itemCount: _files.length,
                itemBuilder: (context, index) {
                  final file = _files[index];
                  final thumb = _thumbnails[file.path];
                  return GestureDetector(
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => VideoPlayerScreen(file: File(file.path)),
                        ),
                      );
                    },
                    child: Column(
                      children: [
                        thumb != null
                            ? Image.memory(thumb, fit: BoxFit.cover, height: 80)
                            : Container(
                                height: 80,
                                color: Colors.grey,
                                child: const Icon(Icons.videocam),
                              ),
                        Text(
                          file.path.split("/").last,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12),
                        ),
                      ],
                    ),
                  );
                },
              ),
      )],
      ),
    );
  }
}

class VideoPlayerScreen extends StatefulWidget {
  final File file;
  const VideoPlayerScreen({super.key, required this.file});

  @override
  State<VideoPlayerScreen> createState() => _VideoPlayerScreenState();
}

class _VideoPlayerScreenState extends State<VideoPlayerScreen> {
  late VideoPlayerController _videoController;

  @override
  void initState() {
    super.initState();
    _videoController = VideoPlayerController.file(widget.file)
      ..initialize().then((_) {
        setState(() {});
        _videoController.play();
      });
  }

  @override
  void dispose() {
    _videoController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Odtwarzanie")),
      body: Center(
        child: _videoController.value.isInitialized
            ? AspectRatio(
                aspectRatio: _videoController.value.aspectRatio,
                child: VideoPlayer(_videoController),
              )
            : const CircularProgressIndicator(),
      ),
    );
  }
}
