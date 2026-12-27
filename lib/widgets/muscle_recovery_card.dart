import 'package:material_ui/material_ui.dart';
import 'package:dyplom/l10n/generated/app_localizations.dart';
import '../models/exercise.dart';
import '../services/muscle_recovery_tracker.dart';
import '../constants/app_colors.dart';
import 'muscle_recovery_map.dart' show recoveryStatusColor;

class MuscleRecoveryCard extends StatelessWidget {
  final Map<MuscleGroup, int> daysSinceTraining;
  final Map<MuscleGroup, double> recoveryPriorities;

  const MuscleRecoveryCard({
    super.key,
    required this.daysSinceTraining,
    required this.recoveryPriorities,
  });

  @override
  Widget build(BuildContext context) {
    final tracker = MuscleRecoveryTracker();
    final musclesToTrain = tracker.getMusclesToTrain(recoveryPriorities);
    final musclesToRest = tracker.getMusclesToRest(recoveryPriorities);

    return Card(
      margin: const EdgeInsets.all(16),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.fitness_center,
                    color: Theme.of(context).colorScheme.primary),
                const SizedBox(width: 8),
                Text(
                  AppLocalizations.of(context)!.muscleRecovery,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ],
            ),
            const SizedBox(height: 16),
            if (musclesToTrain.isNotEmpty) ...[
              _buildSectionHeader(
                context,
                AppLocalizations.of(context)!.readyToTrain,
                Colors.green,
              ),
              const SizedBox(height: 8),
              ...musclesToTrain.take(5).map((muscle) => _buildMuscleRow(
                    context,
                    muscle,
                    daysSinceTraining[muscle] ?? 0,
                    recoveryPriorities[muscle] ?? 0.5,
                  )),
              const SizedBox(height: 16),
            ],
            _buildSectionHeader(
              context,
              AppLocalizations.of(context)!.inRecovery,
              Colors.orange,
            ),
            const SizedBox(height: 8),
            ..._getRecoveringMuscles().take(3).map((muscle) => _buildMuscleRow(
                  context,
                  muscle,
                  daysSinceTraining[muscle] ?? 0,
                  recoveryPriorities[muscle] ?? 0.5,
                )),
            if (musclesToRest.isNotEmpty) ...[
              const SizedBox(height: 16),
              _buildSectionHeader(
                context,
                AppLocalizations.of(context)!.requireRest,
                Colors.red,
              ),
              const SizedBox(height: 8),
              ...musclesToRest.take(3).map((muscle) => _buildMuscleRow(
                    context,
                    muscle,
                    daysSinceTraining[muscle] ?? 0,
                    recoveryPriorities[muscle] ?? 0.5,
                  )),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildSectionHeader(BuildContext context, String title, Color color) {
    return Row(
      children: [
        Container(
          width: 4,
          height: 20,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          title,
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
                color: color,
              ),
        ),
      ],
    );
  }

  Widget _buildMuscleRow(
    BuildContext context,
    MuscleGroup muscle,
    int days,
    double priority,
  ) {
    final displayName = MuscleRecoveryTracker.getMuscleGroupDisplayName(muscle);
    final color = _getPriorityColor(priority);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              displayName,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
              color: Color.fromRGBO(
                color.r.toInt(),
                color.g.toInt(),
                color.b.toInt(),
                0.2,
              ),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              days >= 10
                  ? '10+ ${_getDaysWord(10)}'
                  : '$days ${_getDaysWord(days)}',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: color,
                    fontWeight: FontWeight.w600,
                  ),
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 60,
            child: LinearProgressIndicator(
              value: priority.clamp(0.0, 1.0),
              backgroundColor: AppColors.divider,
              valueColor: AlwaysStoppedAnimation<Color>(color),
            ),
          ),
        ],
      ),
    );
  }

  Color _getPriorityColor(double priority) =>
      recoveryStatusColor(MuscleRecoveryTracker.statusFor(priority));

  String _getDaysWord(int days) {
    if (days % 10 == 1 && days % 100 != 11) {
      return 'day';
    } else if ([2, 3, 4].contains(days % 10) &&
        ![12, 13, 14].contains(days % 100)) {
      return 'days';
    } else {
      return 'days';
    }
  }

  List<MuscleGroup> _getRecoveringMuscles() {
    return recoveryPriorities.entries
        .where((e) {
          final s = MuscleRecoveryTracker.statusFor(e.value);
          return s == RecoveryStatus.recovering ||
              s == RecoveryStatus.almostReady;
        })
        .map((e) => e.key)
        .toList()
      ..sort(
          (a, b) => recoveryPriorities[b]!.compareTo(recoveryPriorities[a]!));
  }
}

class MuscleRecoveryCompact extends StatelessWidget {
  final Map<MuscleGroup, int> daysSinceTraining;
  final Map<MuscleGroup, double> recoveryPriorities;

  const MuscleRecoveryCompact({
    super.key,
    required this.daysSinceTraining,
    required this.recoveryPriorities,
  });

  @override
  Widget build(BuildContext context) {
    final tracker = MuscleRecoveryTracker();
    final musclesToTrain = tracker.getMusclesToTrain(recoveryPriorities);

    if (musclesToTrain.isEmpty) {
      return const SizedBox.shrink();
    }

    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.flash_on, color: Colors.green, size: 20),
                const SizedBox(width: 8),
                Text(
                  AppLocalizations.of(context)!.readyToTrainColon,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: musclesToTrain.take(4).map((muscle) {
                final displayName =
                    MuscleRecoveryTracker.getMuscleGroupDisplayName(muscle);
                final days = daysSinceTraining[muscle] ?? 0;
                return Chip(
                  avatar: const Icon(Icons.check_circle,
                      size: 16, color: Colors.green),
                  label: Text(
                      '$displayName (${AppLocalizations.of(context)!.durationDaysCount(days)})'),
                  visualDensity: VisualDensity.compact,
                );
              }).toList(),
            ),
          ],
        ),
      ),
    );
  }
}
