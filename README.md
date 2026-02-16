# Math Quiz App

A Flutter math quiz application with OpenTelemetry and Logging.

## Setup

1.  Ensure you have Flutter installed.
2.  Run `flutter pub get` to install dependencies.

## Running the App

To run the application:

```bash
flutter run
```

## Running Tests

To run the comprehensive test suite:

```bash
flutter test
```

## Features

-   Interactive Math Quiz with 20 questions.
-   Timer-based logic (15 seconds per question).
-   Tutorial integration via YouTube search (handled by `url_launcher`).
-   **Logging**: Uses `package:logging` for detailed app logs.
-   **OpenTelemetry**: Uses `package:opentelemetry` and `opentelemetry_sdk` for tracing user interactions (configured with ConsoleSpanExporter).

## Project Structure

-   `lib/main.dart`: Main application logic, OTel setup, and embedded quiz data.
-   `android/app/src/main/AndroidManifest.xml`: Android configuration including `url_launcher` queries.
-   `test/widget_test.dart`: Widget tests covering gameplay and interactions.
