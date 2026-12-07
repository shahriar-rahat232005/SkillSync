
# SkillSync AI Recommendation Model

## Overview

SkillSync uses a lightweight TensorFlow Lite neural network
to estimate compatibility between users and projects.

The model is designed for local inference on Android devices.

## Input Features

| Feature | Synthetic target weight |
|---|---:|
| Required skill coverage | 50% |
| Skill similarity | 20% |
| Category preference | 15% |
| Team capacity | 10% |
| Deadline suitability | 5% |

All input features are normalized between 0 and 1.

## Model Architecture

- Input layer: 5 numerical features
- Hidden layer 1: 16 neurons with ReLU activation
- Hidden layer 2: 8 neurons with ReLU activation
- Output layer: 1 neuron with sigmoid activation
- Optimizer: Adam
- Loss function: Mean Squared Error

## Training Dataset

The model uses 20,000 synthetic feature samples.

- Training: 80%
- Validation: 10%
- Testing: 10%

Synthetic compatibility targets are generated using
predefined feature weights.

The model has not been trained on actual user behavior.

## Output

The model produces a compatibility score between 0 and 1.

The Flutter application converts the score into a
percentage between 0 and 100.

## Training Instructions

Create a Python virtual environment and install the
dependencies listed in requirements.txt.

Run:

    .venv\Scripts\python.exe train_recommendation_model.py

## Generated Files

- mobile/assets/models/project_recommendation.tflite
- mobile/assets/models/recommendation_metadata.json
- ai-model/training_report.json

## Technologies

- Python
- NumPy
- TensorFlow
- TensorFlow Lite
- Flutter

## Limitations

The model approximates a predefined compatibility function.

The synthetic test results do not demonstrate accuracy
on real user preferences or collaboration outcomes.

Future versions may use anonymized interaction data
to improve recommendation quality.
