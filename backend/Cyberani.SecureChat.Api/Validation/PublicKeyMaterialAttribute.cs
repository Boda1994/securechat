using System.ComponentModel.DataAnnotations;

namespace Cyberani.SecureChat.Api.Validation;

[AttributeUsage(AttributeTargets.Property | AttributeTargets.Parameter)]
public sealed class PublicKeyMaterialAttribute : ValidationAttribute
{
    protected override ValidationResult? IsValid(object? value, ValidationContext validationContext)
    {
        if (value is null)
        {
            return ValidationResult.Success;
        }

        if (value is string text && PublicKeyRules.IsAcceptable(text))
        {
            return ValidationResult.Success;
        }

        return new ValidationResult("Public key material must be a base64-encoded public key or a PEM public key, and must not be a private key.");
    }
}
