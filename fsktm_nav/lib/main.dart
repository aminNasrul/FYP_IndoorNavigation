import 'package:flutter/material.dart';
import 'screens/landing_page.dart';

void main() {
  runApp(
    MaterialApp(
      title: 'FSKTM Indoor Wayfinder',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorSchemeSeed: const Color(0xFF7F1D1D),
      ),
      home: const LandingPage(),
    ),
  );
}