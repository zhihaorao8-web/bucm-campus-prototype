import 'package:flutter/material.dart';

import '../../domain/library_seats.dart';

TimeOfDay libraryTimeOfDay(int minutes) =>
    TimeOfDay(hour: minutes ~/ 60, minute: minutes % 60);

int libraryTimeMinutes(TimeOfDay time) => time.hour * 60 + time.minute;

String formatLibraryTime(TimeOfDay time) =>
    formatLibraryClock(time.hour, time.minute);
