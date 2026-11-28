import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/entities/scan_history_entry.dart';
import '../../domain/usecases/clear_scan_history_usecase.dart';
import '../../domain/usecases/get_scan_history_usecase.dart';

abstract class HistoryEvent {}

class LoadScanHistoryEvent extends HistoryEvent {}

class FilterScanHistoryEvent extends HistoryEvent {
  final HistoryRiskFilter filter;
  FilterScanHistoryEvent(this.filter);
}

class ClearScanHistoryEvent extends HistoryEvent {}

sealed class HistoryState {}

class HistoryLoadingState extends HistoryState {}

class HistoryLoadedState extends HistoryState {
  final List<ScanHistoryEntry> allEntries;
  final HistoryRiskFilter activeFilter;
  final bool isClearing;

  HistoryLoadedState({
    required Iterable<ScanHistoryEntry> allEntries,
    this.activeFilter = HistoryRiskFilter.all,
    this.isClearing = false,
  }) : allEntries = List.unmodifiable(allEntries);

  List<ScanHistoryEntry> get filteredEntries => allEntries
      .where((entry) => activeFilter.matches(entry.semaphore))
      .toList(growable: false);
}

class HistoryErrorState extends HistoryState {
  final String errorMessage;
  HistoryErrorState(this.errorMessage);
}

class HistoryBloc extends Bloc<HistoryEvent, HistoryState> {
  final GetScanHistoryUseCase getScanHistoryUseCase;
  final ClearScanHistoryUseCase clearScanHistoryUseCase;

  HistoryBloc({
    required this.getScanHistoryUseCase,
    required this.clearScanHistoryUseCase,
  }) : super(HistoryLoadingState()) {
    on<LoadScanHistoryEvent>(_onLoad);
    on<FilterScanHistoryEvent>(_onFilter);
    on<ClearScanHistoryEvent>(_onClear);
  }

  Future<void> _onLoad(
    LoadScanHistoryEvent event,
    Emitter<HistoryState> emit,
  ) async {
    final previousFilter = state is HistoryLoadedState
        ? (state as HistoryLoadedState).activeFilter
        : HistoryRiskFilter.all;

    emit(HistoryLoadingState());
    try {
      final entries = await getScanHistoryUseCase();
      emit(
        HistoryLoadedState(
          allEntries: entries,
          activeFilter: previousFilter,
        ),
      );
    } catch (_) {
      emit(
        HistoryErrorState(
          'Could not load scan history. Please try again.',
        ),
      );
    }
  }

  void _onFilter(
    FilterScanHistoryEvent event,
    Emitter<HistoryState> emit,
  ) {
    final current = state;
    if (current is HistoryLoadedState) {
      emit(
        HistoryLoadedState(
          allEntries: current.allEntries,
          activeFilter: event.filter,
          isClearing: current.isClearing,
        ),
      );
    }
  }

  Future<void> _onClear(
    ClearScanHistoryEvent event,
    Emitter<HistoryState> emit,
  ) async {
    final current = state;
    final previousFilter = current is HistoryLoadedState
        ? current.activeFilter
        : HistoryRiskFilter.all;

    if (current is HistoryLoadedState) {
      emit(
        HistoryLoadedState(
          allEntries: current.allEntries,
          activeFilter: previousFilter,
          isClearing: true,
        ),
      );
    } else {
      emit(HistoryLoadingState());
    }

    try {
      await clearScanHistoryUseCase();
      emit(
        HistoryLoadedState(
          allEntries: const [],
          activeFilter: previousFilter,
        ),
      );
    } catch (_) {
      emit(
        HistoryErrorState(
          'Could not clear scan history. Please try again.',
        ),
      );
    }
  }
}
