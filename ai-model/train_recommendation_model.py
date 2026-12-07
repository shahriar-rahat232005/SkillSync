
import os

os.environ["TF_CPP_MIN_LOG_LEVEL"] = "2"

import json
from pathlib import Path

import numpy as np
import tensorflow as tf


# ============================================================
# Configuration
# ============================================================

SEED = 42
SAMPLE_COUNT = 20000
EPOCHS = 30
BATCH_SIZE = 64

BASE_DIR = Path(__file__).resolve().parent

MODEL_DIR = (
    BASE_DIR.parent
    / "mobile"
    / "assets"
    / "models"
)

MODEL_PATH = MODEL_DIR / "project_recommendation.tflite"
METADATA_PATH = MODEL_DIR / "recommendation_metadata.json"
REPORT_PATH = BASE_DIR / "training_report.json"

FEATURE_NAMES = [
    "skill_coverage",
    "skill_similarity",
    "category_preference",
    "team_capacity",
    "deadline_suitability",
]

FEATURE_WEIGHTS = np.array(
    [0.50, 0.20, 0.15, 0.10, 0.05],
    dtype=np.float32,
)

tf.keras.utils.set_random_seed(SEED)


# ============================================================
# Synthetic training dataset
# ============================================================

def generate_dataset(sample_count):
    rng = np.random.default_rng(SEED)

    features = rng.uniform(
        0.0,
        1.0,
        size=(sample_count, len(FEATURE_NAMES)),
    ).astype(np.float32)

    # Jaccard similarity cannot exceed required skill coverage.
    features[:, 1] *= features[:, 0]

    # Synthetic compatibility targets.
    scores = features @ FEATURE_WEIGHTS

    scores = np.clip(
        scores,
        0.0,
        1.0,
    ).astype(np.float32)

    return features, scores.reshape(-1, 1)


# ============================================================
# Dataset splitting
# ============================================================

def split_dataset(features, scores):
    rng = np.random.default_rng(SEED)

    indices = rng.permutation(len(features))

    features = features[indices]
    scores = scores[indices]

    train_end = int(len(features) * 0.80)
    validation_end = int(len(features) * 0.90)

    x_train = features[:train_end]
    y_train = scores[:train_end]

    x_validation = features[train_end:validation_end]
    y_validation = scores[train_end:validation_end]

    x_test = features[validation_end:]
    y_test = scores[validation_end:]

    return (
        x_train,
        y_train,
        x_validation,
        y_validation,
        x_test,
        y_test,
    )


# ============================================================
# Neural network
# ============================================================

def build_model():
    model = tf.keras.Sequential(
        [
            tf.keras.layers.Input(
                shape=(len(FEATURE_NAMES),),
                dtype=tf.float32,
                name="project_features",
            ),

            tf.keras.layers.Dense(
                16,
                activation="relu",
            ),

            tf.keras.layers.Dense(
                8,
                activation="relu",
            ),

            tf.keras.layers.Dense(
                1,
                activation="sigmoid",
                name="compatibility_score",
            ),
        ],
        name="skillsync_recommendation_model",
    )

    model.compile(
        optimizer=tf.keras.optimizers.Adam(
            learning_rate=0.001,
        ),
        loss="mean_squared_error",
        metrics=["mean_absolute_error"],
    )

    return model


# ============================================================
# Train the model
# ============================================================

def train_model(
    model,
    x_train,
    y_train,
    x_validation,
    y_validation,
):
    early_stopping = tf.keras.callbacks.EarlyStopping(
        monitor="val_loss",
        patience=5,
        restore_best_weights=True,
    )

    history = model.fit(
        x_train,
        y_train,
        validation_data=(
            x_validation,
            y_validation,
        ),
        epochs=EPOCHS,
        batch_size=BATCH_SIZE,
        callbacks=[early_stopping],
        verbose=1,
    )

    return history


# ============================================================
# TensorFlow Lite export
# ============================================================

def export_tflite_model(model):
    MODEL_DIR.mkdir(
        parents=True,
        exist_ok=True,
    )

    converter = tf.lite.TFLiteConverter.from_keras_model(
        model
    )

    # Keep float32 inputs and outputs for Flutter inference.
    converter.target_spec.supported_ops = [
        tf.lite.OpsSet.TFLITE_BUILTINS
    ]

    tflite_model = converter.convert()

    MODEL_PATH.write_bytes(tflite_model)

    print("\nTensorFlow Lite model exported:")
    print(MODEL_PATH)
    print(f"Model size: {len(tflite_model)} bytes")


# ============================================================
# TensorFlow Lite inference verification
# ============================================================

def verify_tflite_model(model, x_test, y_test):
    interpreter = tf.lite.Interpreter(
        model_path=str(MODEL_PATH)
    )

    interpreter.allocate_tensors()

    input_details = interpreter.get_input_details()[0]
    output_details = interpreter.get_output_details()[0]

    assert list(input_details["shape"]) == [1, 5]
    assert list(output_details["shape"]) == [1, 1]
    assert input_details["dtype"] == np.float32
    assert output_details["dtype"] == np.float32

    predictions = []

    for features in x_test:
        input_data = features.reshape(1, 5).astype(
            np.float32
        )

        interpreter.set_tensor(
            input_details["index"],
            input_data,
        )

        interpreter.invoke()

        output_data = interpreter.get_tensor(
            output_details["index"]
        )

        predictions.append(
            float(output_data[0][0])
        )

    predictions = np.asarray(
        predictions,
        dtype=np.float32,
    ).reshape(-1, 1)

    keras_predictions = model.predict(
        x_test,
        verbose=0,
    )

    mae = float(
        np.mean(
            np.abs(predictions - y_test)
        )
    )

    conversion_error = float(
        np.max(
            np.abs(
                predictions - keras_predictions
            )
        )
    )

    assert np.all(np.isfinite(predictions))
    assert np.all(predictions >= 0.0)
    assert np.all(predictions <= 1.0)

    print("\nTensorFlow Lite verification:")
    print("Input shape:", input_details["shape"])
    print("Output shape:", output_details["shape"])
    print(f"Mean absolute error: {mae:.6f}")
    print(f"Conversion error: {conversion_error:.8f}")

    if mae > 0.05:
        raise RuntimeError(
            "Model error exceeds the acceptable threshold."
        )

    if conversion_error > 0.001:
        raise RuntimeError(
            "TensorFlow Lite conversion mismatch."
        )

    return mae, conversion_error


# ============================================================
# Test recommendation scenarios
# ============================================================

def test_recommendations():
    interpreter = tf.lite.Interpreter(
        model_path=str(MODEL_PATH)
    )

    interpreter.allocate_tensors()

    input_index = interpreter.get_input_details()[0]["index"]
    output_index = interpreter.get_output_details()[0]["index"]

    scenarios = {
        "Excellent match": [
            1.0, 0.9, 1.0, 0.8, 1.0
        ],

        "Good match": [
            0.8, 0.7, 0.8, 0.7, 0.8
        ],

        "Moderate match": [
            0.5, 0.4, 0.5, 0.6, 0.5
        ],

        "Poor match": [
            0.2, 0.1, 0.2, 0.3, 0.4
        ],

        "Very poor match": [
            0.0, 0.0, 0.0, 0.2, 0.1
        ],
    }

    results = {}

    print("\nRecommendation scenario tests:")

    for name, values in scenarios.items():
        input_data = np.array(
            [values],
            dtype=np.float32,
        )

        interpreter.set_tensor(
            input_index,
            input_data,
        )

        interpreter.invoke()

        output = interpreter.get_tensor(
            output_index
        )

        score = float(output[0][0])

        results[name] = round(
            score * 100,
            2,
        )

        print(
            f"{name}: {score * 100:.2f}%"
        )

    ordered_scores = list(results.values())

    assert all(
        first > second
        for first, second in zip(
            ordered_scores,
            ordered_scores[1:],
        )
    ), "Recommendation ranking test failed."

    return results


# ============================================================
# Export model metadata and training report
# ============================================================

def save_reports(
    history,
    test_loss,
    test_mae,
    tflite_mae,
    conversion_error,
    scenario_results,
):
    metadata = {
        "model_name": "SkillSync Project Recommendation",
        "model_version": "1.0.0",
        "model_file": MODEL_PATH.name,
        "training_data": "synthetic",
        "input_shape": [1, 5],
        "output_shape": [1, 1],
        "input_dtype": "float32",
        "output_dtype": "float32",
        "input_range": [0.0, 1.0],
        "output_range": [0.0, 1.0],
        "features": FEATURE_NAMES,
        "target_weights": [
            float(weight)
            for weight in FEATURE_WEIGHTS
        ],
    }

    report = {
        "tensorflow_version": tf.__version__,
        "numpy_version": np.__version__,
        "random_seed": SEED,
        "sample_count": SAMPLE_COUNT,
        "training_samples": int(SAMPLE_COUNT * 0.80),
        "validation_samples": int(SAMPLE_COUNT * 0.10),
        "test_samples": int(SAMPLE_COUNT * 0.10),
        "epochs_completed": len(history.history["loss"]),
        "test_loss": float(test_loss),
        "test_mae": float(test_mae),
        "tflite_mae": float(tflite_mae),
        "conversion_error": float(conversion_error),
        "model_size_bytes": MODEL_PATH.stat().st_size,
        "scenario_results": scenario_results,
        "training_data_type": "synthetic",
    }

    METADATA_PATH.write_text(
        json.dumps(metadata, indent=2),
        encoding="utf-8",
    )

    REPORT_PATH.write_text(
        json.dumps(report, indent=2),
        encoding="utf-8",
    )

    print("\nModel metadata saved:")
    print(METADATA_PATH)

    print("\nTraining report saved:")
    print(REPORT_PATH)


# ============================================================
# Main execution
# ============================================================

def main():
    print("=" * 60)
    print("SkillSync AI Recommendation Model")
    print("=" * 60)

    print("TensorFlow:", tf.__version__)
    print("NumPy:", np.__version__)

    features, scores = generate_dataset(
        SAMPLE_COUNT
    )

    (
        x_train,
        y_train,
        x_validation,
        y_validation,
        x_test,
        y_test,
    ) = split_dataset(
        features,
        scores,
    )

    print("\nDataset:")
    print("Training:", len(x_train))
    print("Validation:", len(x_validation))
    print("Testing:", len(x_test))

    model = build_model()

    model.summary()

    history = train_model(
        model,
        x_train,
        y_train,
        x_validation,
        y_validation,
    )

    test_loss, test_mae = model.evaluate(
        x_test,
        y_test,
        verbose=0,
    )

    print("\nModel evaluation:")
    print(f"Test loss: {test_loss:.6f}")
    print(f"Test MAE: {test_mae:.6f}")

    export_tflite_model(model)

    tflite_mae, conversion_error = verify_tflite_model(
        model,
        x_test,
        y_test,
    )

    scenario_results = test_recommendations()

    save_reports(
        history,
        test_loss,
        test_mae,
        tflite_mae,
        conversion_error,
        scenario_results,
    )

    print("\n" + "=" * 60)
    print("MODEL TRAINING AND EXPORT COMPLETED SUCCESSFULLY")
    print("=" * 60)


if __name__ == "__main__":
    main()
