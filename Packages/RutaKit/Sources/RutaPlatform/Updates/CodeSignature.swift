import Foundation
import RutaCore
import Security

/// An app's code signature on disk, for telling whether an update comes from
/// whoever signed the running app.
///
/// macOS asks the same question before it lets an updated app keep its
/// Accessibility permission: does the new app meet the old one's *designated
/// requirement*? For a release that is Ruta's bundle ID plus the certificate
/// releases are signed with. So an update that passes here is trusted, and
/// also keeps the user's permission.
struct CodeSignature {
    private let code: SecStaticCode

    /// The signature of the app at `url`, or nil when there's no app there.
    init?(of url: URL) {
        var code: SecStaticCode?
        guard SecStaticCodeCreateWithPath(url as CFURL, [], &code) == errSecSuccess, let code else { return nil }
        self.code = code
    }

    /// Whether this app is intact, and signed by whoever signed `other`.
    ///
    /// An unsigned `other` has no signer to compare with. One signed ad hoc
    /// requires its own exact bytes, so only it passes. Neither can be
    /// updated.
    func isSignedLike(_ other: CodeSignature) -> Bool {
        var requirement: SecRequirement?
        guard SecCodeCopyDesignatedRequirement(other.code, [], &requirement) == errSecSuccess, let requirement else {
            return false
        }
        let everything = SecCSFlags(
            rawValue: kSecCSCheckAllArchitectures | kSecCSCheckNestedCode | kSecCSStrictValidate)
        return SecStaticCodeCheckValidity(code, everything, requirement) == errSecSuccess
    }
}
