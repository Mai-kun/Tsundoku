const firstGoalYear = 1900;
const lastGoalYear = 2200;

int? parseGoalYear(String input) {
  final year = int.tryParse(input.trim(), radix: 10);
  return year != null && year >= firstGoalYear && year <= lastGoalYear
      ? year
      : null;
}
