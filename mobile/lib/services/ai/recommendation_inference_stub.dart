class RecommendationInference {
  Future<bool> initialize() async {
    return false;
  }

  double predict(List<double> features) {
    throw UnsupportedError(
      'Native TensorFlow Lite inference is unavailable '
      'on this platform.',
    );
  }

  void dispose() {}
}
