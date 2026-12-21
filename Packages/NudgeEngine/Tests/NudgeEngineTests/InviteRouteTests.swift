import Testing
@testable import NudgeEngine

/// Which ways an invite can go out for the address it is for (spec #127, Invite; #217's mockup).
struct InviteRouteTests {
    @Test(arguments: ["casey.morgan@example.com", "  Casey@example.com ", "a@example.com"])
    func anEmailAddressIsAnEmail(_ address: String) {
        #expect(InviteAddressKind(address: address) == .email)
    }

    @Test(arguments: ["+1 (555) 010-0134", "5550100134", "555-0100"])
    func aPhoneNumberIsAPhone(_ address: String) {
        #expect(InviteAddressKind(address: address) == .phone)
    }

    @Test(arguments: ["", "  ", "casey", "casey@", "@example.com", "casey@icloud", "555", "12-34"])
    func anythingElseIsNeitherYet(_ address: String) {
        #expect(InviteAddressKind(address: address) == nil)
    }

    @Test func anEmailCanBeMailedOrItsLinkCopied() {
        #expect(InviteAddressKind.email.routes == [.mail, .copyLink])
        #expect(InviteAddressKind.email.naturalRoute == .mail)
    }

    @Test func aPhoneNumberCanBeTextedOrItsLinkCopied() {
        #expect(InviteAddressKind.phone.routes == [.messages, .copyLink])
        #expect(InviteAddressKind.phone.naturalRoute == .messages)
    }

    @Test func aPickThatFitsIsKept() {
        #expect(InviteAddressKind.email.route(preferring: .copyLink) == .copyLink)
        #expect(InviteAddressKind.phone.route(preferring: .copyLink) == .copyLink)
        #expect(InviteAddressKind.phone.route(preferring: .messages) == .messages)
    }

    @Test func aPickThatNoLongerFitsReturnsToTheNaturalRoute() {
        #expect(InviteAddressKind.phone.route(preferring: .mail) == .messages)
        #expect(InviteAddressKind.email.route(preferring: .messages) == .mail)
    }

    @Test func noPickGivesTheNaturalRoute() {
        #expect(InviteAddressKind.email.route(preferring: nil) == .mail)
        #expect(InviteAddressKind.phone.route(preferring: nil) == .messages)
    }

    @Test(arguments: [
        ("  Casey@example.com ", "Casey@example.com"),
        ("casey.morgan@example.com", "casey.morgan@example.com"),
    ])
    func anEmailIsLookedUpAsWrittenOnceTrimmed(address: String, key: String) {
        #expect(InviteAddressKind.email.lookupKey(for: address) == key)
    }

    @Test(arguments: [
        ("+1 (555) 010-0134", "+15550100134"),
        (" (555) 010-0134 ", "5550100134"),
        ("555-0100", "5550100"),
    ])
    func aPhoneNumberIsLookedUpAsItsDigitsWithALeadingPlusKept(address: String, key: String) {
        #expect(InviteAddressKind.phone.lookupKey(for: address) == key)
    }
}
