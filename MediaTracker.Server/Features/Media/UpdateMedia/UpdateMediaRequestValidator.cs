using FluentValidation;

namespace MediaTracker.Server.Features.Media.UpdateMedia;

public sealed class UpdateMediaRequestValidator : AbstractValidator<UpdateMediaRequest>
{
    public UpdateMediaRequestValidator()
    {
        RuleFor(x => x.Title)
            .NotEmpty()
            .MaximumLength(250)
            .When(x => x.Title is not null);

        RuleFor(x => x.Score)
            .InclusiveBetween(1, 10)
            .When(x => x.Score.HasValue);

        RuleFor(x => x.HoursPlayed)
            .GreaterThanOrEqualTo(0)
            .When(x => x.HoursPlayed.HasValue);

        RuleFor(x => x.DurationMinutes)
            .GreaterThanOrEqualTo(0)
            .When(x => x.DurationMinutes.HasValue);
    }
}
