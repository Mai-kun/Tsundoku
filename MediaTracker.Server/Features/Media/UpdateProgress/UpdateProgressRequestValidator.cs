using FluentValidation;

namespace MediaTracker.Server.Features.Media.UpdateProgress;

public sealed class UpdateProgressRequestValidator : AbstractValidator<UpdateProgressRequest>
{
    public UpdateProgressRequestValidator()
    {
        RuleFor(x => x.CurrentProgress)
            .GreaterThanOrEqualTo(0);
        RuleFor(x => x.BookUnit)
            .Must(unit => unit is null or "pages" or "chapters" or "volumes")
            .WithMessage("BookUnit must be pages, chapters, or volumes.");
    }
}
