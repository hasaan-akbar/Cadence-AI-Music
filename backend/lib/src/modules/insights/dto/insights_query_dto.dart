import '../../../shared/exceptions/api_exception.dart';
import '../models/insights_models.dart';

/// Validated query parameters for `GET /api/v1/insights` and `/export`.
class InsightsQueryDto {
  const InsightsQueryDto({this.period = InsightsPeriodValues.week});

  final String period;

  factory InsightsQueryDto.fromQueryParameters(Map<String, String> params) {
    final rawPeriod =
        params['period']?.trim().toLowerCase() ?? InsightsPeriodValues.week;
    if (!InsightsPeriodValues.allValues.contains(rawPeriod)) {
      throw BadRequestException(
        'Invalid period "$rawPeriod". Allowed: '
        '${InsightsPeriodValues.allValues.join(', ')}.',
      );
    }
    return InsightsQueryDto(period: rawPeriod);
  }
}
