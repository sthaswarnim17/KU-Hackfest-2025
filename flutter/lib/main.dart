import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:tflite_flutter/tflite_flutter.dart';
import 'package:image/image.dart' as img;
import 'package:syncfusion_flutter_gauges/gauges.dart';

void main() {
  runApp(PM25App());
}

class PM25App extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'PM2.5 Predictor',
      theme: ThemeData(primarySwatch: Colors.indigo),
      home: WelcomeScreen(),
    );
  }
}

class WelcomeScreen extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [Colors.indigo.shade100, Colors.blue.shade100],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Image.asset('assets/vayu.png', width: 150),
              SizedBox(height: 20),
              Text(
                'Making The Invisible, Visible !',
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  color: Colors.indigo,
                ),
                textAlign: TextAlign.center,
              ),
              SizedBox(height: 40),
              FutureBuilder(
                future: Future.delayed(Duration(milliseconds: 1500), () {
                  Navigator.pushReplacement(
                    context,
                    MaterialPageRoute(builder: (context) => PM25HomePage()),
                  );
                }),
                builder: (context, snapshot) {
                  return CircularProgressIndicator(color: Colors.indigo);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class PM25HomePage extends StatefulWidget {
  @override
  _PM25HomePageState createState() => _PM25HomePageState();
}

class _PM25HomePageState extends State<PM25HomePage> {
  File? _image;
  final ImagePicker _picker = ImagePicker();
  Interpreter? _interpreter;
  String _prediction = "Prediction will appear here";
  double _aqiValue = 0;

  @override
  void initState() {
    super.initState();
    _loadModel();
  }

  Future<void> _loadModel() async {
    try {
      _interpreter = await Interpreter.fromAsset('assets/pm25_model.tflite');
    } catch (e) {
      setState(() {
        _prediction = "Model failed to load";
      });
    }
  }

  Future<void> _pickImage(ImageSource source) async {
    final XFile? pickedFile = await _picker.pickImage(source: source);
    if (pickedFile != null) {
      setState(() {
        _image = File(pickedFile.path);
        _prediction = "Predicting...";
      });
      await _runModel(File(pickedFile.path));
    }
  }

  Future<void> _runModel(File imageFile) async {
    if (_interpreter == null) return;

    try {
      final imageBytes = await imageFile.readAsBytes();
      img.Image? image = img.decodeImage(imageBytes);
      if (image == null) {
        setState(() {
          _prediction = "Invalid image";
        });
        return;
      }

      int cropSize = image.width < image.height ? image.width : image.height;
      image = img.copyCrop(
        image,
        x: (image.width - cropSize) ~/ 2,
        y: (image.height - cropSize) ~/ 2,
        width: cropSize,
        height: cropSize,
      );

      image = img.copyResize(image, width: 224, height: 224);

      Uint8List bytes = image.getBytes();
      Float32List input = Float32List(224 * 224 * 3);
      int j = 0;
      for (int i = 0; i < bytes.length; i += 4) {
        input[j++] = bytes[i].toDouble() / 255.0;
        input[j++] = bytes[i + 1].toDouble() / 255.0;
        input[j++] = bytes[i + 2].toDouble() / 255.0;
      }

      var output = List.filled(1, 0.0).reshape([1, 1]);
      _interpreter!.run(input.reshape([1, 224, 224, 3]), output);

      double pmValue = output[0][0];
      String category = getAQICategory(pmValue);
      double gaugeValue;

      // Correct mapping to AQI category ranges
      if (category.contains("Good")) {
        gaugeValue = pmValue; // 0-20 directly
      } else if (category.contains("Moderate")) {
        gaugeValue = pmValue; // 21-60
      } else if (category.contains("Unhealthy for Sensitive Groups")) {
        gaugeValue = pmValue; // 61-150
      } else if (category.contains("Unhealthy")) {
        gaugeValue = pmValue; // 151-200
      } else if (category.contains("Very Unhealthy")) {
        gaugeValue = pmValue; // 201-250
      } else {
        gaugeValue = pmValue; // 251+
      }

      setState(() {
        _prediction = "AQI: $category";
        _aqiValue = gaugeValue;
      });
    } catch (e) {
      setState(() {
        _prediction = "Prediction failed";
      });
    }
  }

  String getAQICategory(double pm25) {
    if (pm25 <= 20) return "Good (0–50)";
    if (pm25 <= 60) return "Moderate (50–100)";
    if (pm25 <= 150) return "Unhealthy for Sensitive Groups (100–150)";
    if (pm25 <= 200) return "Unhealthy (151–200)";
    if (pm25 <= 250.4) return "Very Unhealthy (201–250)";
    return "Hazardous (251–300)";
  }

  @override
  void dispose() {
    _interpreter?.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        children: [
          Container(
            color: Colors.transparent,
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Image.asset('assets/vayu.png', width: 120),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: EdgeInsets.all(16),
              child: Column(
                children: [
                  _image == null
                      ? Center(
                          child: Text(
                            'Upload or Capture an Image',
                            style: TextStyle(
                              fontSize: 18,
                              color: Colors.indigo,
                            ),
                          ),
                        )
                      : Card(
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(20),
                          ),
                          elevation: 5,
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(20),
                            child: Image.file(
                              _image!,
                              fit: BoxFit.cover,
                              width: double.infinity,
                            ),
                          ),
                        ),
                  SizedBox(height: 20),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      ElevatedButton.icon(
                        onPressed: () => _pickImage(ImageSource.gallery),
                        icon: Icon(Icons.photo_library),
                        label: Text('Gallery'),
                        style: ElevatedButton.styleFrom(
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(20),
                          ),
                          padding: EdgeInsets.symmetric(
                            horizontal: 20,
                            vertical: 12,
                          ),
                        ),
                      ),
                      ElevatedButton.icon(
                        onPressed: () => _pickImage(ImageSource.camera),
                        icon: Icon(Icons.camera_alt),
                        label: Text('Camera'),
                        style: ElevatedButton.styleFrom(
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(20),
                          ),
                          padding: EdgeInsets.symmetric(
                            horizontal: 20,
                            vertical: 12,
                          ),
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: 20),
                  Card(
                    elevation: 4,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(15),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(16.0),
                      child: Text(
                        _prediction,
                        style: TextStyle(
                          fontSize: 16,
                          color: Colors.grey.shade700,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ),
                  SizedBox(height: 20),
                  Container(
                    height: 300,
                    child: SfRadialGauge(
                      axes: <RadialAxis>[
                        RadialAxis(
                          minimum: 0,
                          maximum: 300,
                          ranges: <GaugeRange>[
                            GaugeRange(
                              startValue: 0,
                              endValue: 50,
                              color: Colors.green,
                            ),
                            GaugeRange(
                              startValue: 50,
                              endValue: 100,
                              color: Colors.yellow,
                            ),
                            GaugeRange(
                              startValue: 100,
                              endValue: 150,
                              color: Colors.orange,
                            ),
                            GaugeRange(
                              startValue: 151,
                              endValue: 200,
                              color: Colors.red,
                            ),
                            GaugeRange(
                              startValue: 201,
                              endValue: 300,
                              color: Colors.purple,
                            ),
                          ],
                          pointers: <GaugePointer>[
                            NeedlePointer(
                              value: _aqiValue,
                              needleColor: Colors.black,
                              knobStyle: KnobStyle(color: Colors.black),
                              enableAnimation: true,
                              animationDuration: 1500,
                              animationType: AnimationType.ease,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  SizedBox(height: 20),
                  Container(
                    padding: EdgeInsets.all(8),
                    child: Image.asset(
                      'assets/aqi.png',
                      width: double.infinity,
                      fit: BoxFit.contain,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
