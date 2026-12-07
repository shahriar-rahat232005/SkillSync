import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:tflite_flutter/tflite_flutter.dart';

class RecommendationInference {
  static const String _modelPath =
      'assets/models/project_recommendation.tflite';

  Interpreter? _interpreter;

  Future<bool>? _initialization;

  bool _disposed = false;

  Future<bool> initialize() {
    if (_disposed) {
      return Future.value(false);
    }

    if (_interpreter != null) {
      return Future.value(true);
    }

    return _initialization ??= _loadModel();
  }

  Future<bool> _loadModel() async {
    if (!Platform.isAndroid) {
      return false;
    }

    Interpreter? interpreter;

    try {
      final options = InterpreterOptions()..threads = 2;

      interpreter = await Interpreter.fromAsset(_modelPath, options: options);

      if (_disposed) {
        interpreter.close();
        return false;
      }

      final inputTensor = interpreter.getInputTensor(0);
      final outputTensor = interpreter.getOutputTensor(0);

      final inputShape = inputTensor.shape;
      final outputShape = outputTensor.shape;

      final validInput =
          inputShape.length == 2 && inputShape[0] == 1 && inputShape[1] == 5;

      final validOutput =
          outputShape.length == 2 && outputShape[0] == 1 && outputShape[1] == 1;

      if (!validInput || !validOutput) {
        throw StateError('Unexpected recommendation model tensor shapes.');
      }

      if (inputTensor.type != TensorType.float32 ||
          outputTensor.type != TensorType.float32) {
        throw StateError('Unexpected recommendation model tensor types.');
      }

      _interpreter = interpreter;

      debugPrint('SkillSync TensorFlow Lite model initialized.');

      return true;
    } catch (error) {
      interpreter?.close();

      debugPrint('TensorFlow Lite initialization failed: $error');

      return false;
    }
  }

  double predict(List<double> features) {
    final interpreter = _interpreter;

    if (_disposed || interpreter == null) {
      throw StateError('Recommendation model is not initialized.');
    }

    if (features.length != 5) {
      throw ArgumentError('The recommendation model requires five features.');
    }

    if (features.any(
      (value) => !value.isFinite || value < 0.0 || value > 1.0,
    )) {
      throw ArgumentError(
        'All recommendation features must be between 0 and 1.',
      );
    }

    final input = [List<double>.from(features)];

    final output = [
      [0.0],
    ];

    interpreter.run(input, output);

    final score = output[0][0];

    if (!score.isFinite) {
      throw StateError('The recommendation model returned an invalid score.');
    }

    return score.clamp(0.0, 1.0).toDouble();
  }

  void dispose() {
    if (_disposed) {
      return;
    }

    _disposed = true;

    _interpreter?.close();
    _interpreter = null;
  }
}
