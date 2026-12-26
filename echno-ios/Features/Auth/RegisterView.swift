import SwiftUI
import UIKit
import EchnoKit

/// The registration screen, laid out as on Android.
///
/// The field set and every validation rule come from `EchnoKit`'s
/// ``RegistrationDraft``, which mirrors the backend's `UserRegistrationDto` and
/// echno-web's `lib/validators`. This file owns presentation only.
///
/// One column of fields on iPhone, straight on the page with a hint under each
/// one whose rule is not obvious, and Create Account at the end. At regular
/// width the fields go two-up and Create Account moves to a bar along the
/// bottom, which rises with the keyboard so the action is always in reach.
/// The order is ``RegistrationField/screenOrder``, Android's.
struct RegisterView: View {

    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.dismiss) private var dismiss
    @Environment(SessionController.self) private var session
    /// Called when the account exists. The presenter signs the new user in
    /// once this sheet has gone — not from here, because the hosted login
    /// presents over the window of the view that asks for it.
    var onRegistered: () -> Void = {}
    @State private var form = RegistrationForm()
    @State private var failure: String?
    @FocusState private var focused: RegistrationField?

    private var isWide: Bool { sizeClass == .regular }

    var body: some View {
        NavigationStack {
            ZStack {
                Echno.background.ignoresSafeArea()

                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(alignment: .leading, spacing: Echno.Space.lg) {
                            Text("Use the account to sign in on the web and in the app. Your company adds you to its organization.")
                                .font(.subheadline)
                                .foregroundStyle(Echno.mutedForeground)
                                .fixedSize(horizontal: false, vertical: true)
                            fields
                            terms
                            if let failure {
                                NoticeCard(message: failure) { self.failure = nil }
                            }
                            if !isWide {
                                submitButton
                                    .padding(.top, Echno.Space.xs)
                                signInLink
                                    .frame(maxWidth: .infinity)
                            }
                        }
                        .frame(maxWidth: isWide ? 960 : 560)
                        .frame(maxWidth: .infinity)
                        .padding(.horizontal, isWide ? Echno.Space.screen : Echno.Space.xl)
                        .padding(.vertical, Echno.Space.sm)
                    }
                    .scrollDismissesKeyboard(.interactively)
                    .onChange(of: form.scrollTarget) { _, target in
                        guard let target else { return }
                        withAnimation(.easeOut(duration: Echno.Motion.deliberate)) {
                            proxy.scrollTo(target, anchor: .center)
                        }
                        if target.isTextEntry { focused = target }
                        form.scrollTarget = nil
                    }
                }
            }
            .safeAreaInset(edge: .bottom) {
                if isWide { actionBar }
            }
            .navigationTitle("Create Account")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") { focused = nil }
                        .fontWeight(.semibold)
                }
            }
        }
    }

    // MARK: Fields

    /// Every field, in screen order: stacked on iPhone, in pairs when wide.
    private var fields: some View {
        VStack(alignment: .leading, spacing: Echno.Space.lg) {
            pair {
                field(.name, "Full Name") {
                    TextField("Full Name", text: $form.name, prompt: Text(""))
                        .textContentType(.name)
                        .textInputAutocapitalization(.words)
                }
            } second: {
                field(.userName, "Username", hint: "4–20 letters, numbers, dots, dashes or underscores") {
                    TextField("Username", text: $form.userName, prompt: Text(""))
                        .textContentType(.username)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }
            }

            pair {
                field(.email, "Email") {
                    TextField("Email", text: $form.email, prompt: Text(""))
                        .textContentType(.emailAddress)
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }
            } second: {
                // No spaces in the example: the rule, shared with echno-web,
                // is digits only after an optional +.
                field(.phone, "Phone", hint: "With the country code, e.g. +919876543210") {
                    TextField("Phone", text: $form.phone, prompt: Text(""))
                        .textContentType(.telephoneNumber)
                        .keyboardType(.phonePad)
                }
            }

            pair {
                EchnoDateField(
                    title: "Date of Birth",
                    prompt: "Select Date",
                    selection: $form.dateOfBirth,
                    range: form.dateOfBirthRange,
                    error: form.error(for: .dateOfBirth)
                )
                .id(RegistrationField.dateOfBirth)
                .accessibilityHint("You must be at least \(RegistrationDraft.minimumAge) years old")
            } second: {
                EchnoField(title: "Gender", isRequired: true, isBoxed: false) {
                    Picker("Gender", selection: $form.gender) {
                        ForEach(Gender.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(minHeight: Echno.Size.field)
                }
                .id(RegistrationField.gender)
            }

            pair {
                VStack(alignment: .leading, spacing: Echno.Space.sm) {
                    field(
                        .password,
                        "Password",
                        hint: "At least 8 characters, with upper and lower case letters, a number and a symbol"
                    ) {
                        EchnoSecureField(title: "Password", text: $form.password)
                            .textContentType(.newPassword)
                    }
                    if !form.password.isEmpty {
                        PasswordStrengthMeter(score: form.passwordStrength)
                    }
                }
            } second: {
                field(.confirmPassword, "Confirm Password") {
                    EchnoSecureField(title: "Confirm Password", text: $form.confirmPassword)
                        .textContentType(.newPassword)
                }
            }

            pair {
                EchnoField(title: "Role", isRequired: true, error: form.error(for: .role)) {
                    Picker("Role", selection: $form.role) {
                        Text("Select a Role").tag(UserRole?.none)
                        ForEach(UserRole.allCases) { Text($0.label).tag(UserRole?.some($0)) }
                    }
                    .pickerStyle(.menu)
                    .tint(form.role == nil ? Echno.mutedForeground : Echno.foreground)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .labelsHidden()
                }
                .id(RegistrationField.role)
            } second: {
                // Half width when wide, as on Android, rather than a lone
                // picker stretched across the form.
                Color.clear.frame(height: 0)
            }
        }
    }

    private var terms: some View {
        VStack(alignment: .leading, spacing: Echno.Space.sm) {
            Toggle(isOn: $form.acceptTerms) {
                Text("I accept the Terms of Service and Privacy Policy")
                    .font(.subheadline)
                    .foregroundStyle(Echno.foreground)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .toggleStyle(.switch)
            .tint(Echno.primary)

            if let error = form.error(for: .acceptTerms) {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(Echno.destructive)
            }
        }
        .padding(.top, Echno.Space.xs)
        .id(RegistrationField.acceptTerms)
    }

    // MARK: Actions

    private var submitButton: some View {
        EchnoPrimaryButton(title: "Create Account", isLoading: form.isSubmitting) {
            submit()
        }
    }

    private var signInLink: some View {
        HStack(spacing: Echno.Space.xs) {
            Text("Already have an account?")
                .foregroundStyle(Echno.mutedForeground)
            Button("Sign In") { dismiss() }
                .foregroundStyle(Echno.primary)
                .fontWeight(.semibold)
                .disabled(form.isSubmitting)
        }
        .font(.footnote)
        .frame(minHeight: Echno.Size.field)
    }

    /// Regular width: the way back to sign in on the left, Create Account on
    /// the right, over a hairline — as wide as the form, so the button lines
    /// up with the fields.
    private var actionBar: some View {
        VStack(spacing: 0) {
            Rectangle().fill(Echno.border).frame(height: Echno.Size.hairline)
            HStack(spacing: Echno.Space.md) {
                signInLink
                Spacer()
                submitButton
                    .frame(width: 260)
            }
            .frame(maxWidth: 960)
            .padding(.horizontal, Echno.Space.screen)
            .padding(.vertical, Echno.Space.lg)
        }
        .frame(maxWidth: .infinity)
        .background(Echno.background)
    }

    // MARK: Behaviour

    private func submit() {
        focused = nil
        failure = nil
        guard form.validate() else {
            // Land the user on the first problem reading down the form, not on
            // whichever key the error dictionary happened to yield first.
            UINotificationFeedbackGenerator().notificationOccurred(.error)
            form.scrollTarget = form.firstInvalidField()
            return
        }
        register()
    }

    private func register() {
        form.isSubmitting = true
        Task {
            defer { form.isSubmitting = false }
            do {
                try await session.register(form.draft)
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                // Registration creates the identity but not a session; the
                // sign-in screen starts one once this sheet is gone.
                onRegistered()
                dismiss()
            } catch RegistrationError.invalidDraft(let fieldErrors) {
                // The service validated too and disagreed with the form. Show
                // what it found rather than a generic failure.
                form.apply(fieldErrors)
                UINotificationFeedbackGenerator().notificationOccurred(.error)
                form.scrollTarget = form.firstInvalidField()
            } catch {
                UINotificationFeedbackGenerator().notificationOccurred(.error)
                failure =
                    (error as? LocalizedError)?.errorDescription
                    ?? "Registration could not be completed."
            }
        }
    }

    // MARK: Building blocks

    /// A text field wired into the keyboard chain, its error, and its scroll id.
    ///
    /// Every text field needs the same five modifiers; applying them here rather
    /// than at each call site is what keeps the Next button working when a field
    /// is added or moved.
    @ViewBuilder
    private func field<Control: View>(
        _ id: RegistrationField,
        _ title: String,
        hint: String? = nil,
        @ViewBuilder control: () -> Control
    ) -> some View {
        EchnoField(title: title, isRequired: true, error: form.error(for: id), hint: hint) {
            control()
                .focused($focused, equals: id)
                .submitLabel(id.next == nil ? .done : .next)
                .onSubmit { focused = id.next }
        }
        .id(id)
    }

    /// Two fields side by side at regular width, stacked when compact.
    @ViewBuilder
    private func pair<A: View, B: View>(
        @ViewBuilder first: () -> A,
        @ViewBuilder second: () -> B
    ) -> some View {
        if isWide {
            HStack(alignment: .top, spacing: Echno.Space.xxl) {
                first().frame(maxWidth: .infinity, alignment: .leading)
                second().frame(maxWidth: .infinity, alignment: .leading)
            }
        } else {
            VStack(spacing: Echno.Space.lg) {
                first(); second()
            }
        }
    }
}

/// Five segments, one per satisfied password rule.
///
/// Gives the rules a shape while the user is typing, rather than revealing them
/// one refusal at a time after each submit.
private struct PasswordStrengthMeter: View {
    let score: Int

    /// The bar's fill — a graphical object, so the vivid values apply.
    private var fill: Color {
        switch score {
        case 0...2: Echno.destructive
        case 3...4: Echno.warning
        default: Echno.success
        }
    }

    /// The label beside it — text, so the darker variants apply.
    private var labelColour: Color {
        switch score {
        case 0...2: Echno.destructive
        case 3...4: Echno.warning
        default: Echno.success
        }
    }

    private var label: String {
        switch score {
        case 0...2: "Weak"
        case 3...4: "Getting There"
        default: "Strong"
        }
    }

    var body: some View {
        HStack(spacing: Echno.Space.sm) {
            HStack(spacing: Echno.Space.xs) {
                ForEach(0..<5, id: \.self) { index in
                    Capsule()
                        .fill(index < score ? fill : Echno.track)
                        .frame(height: 4)
                }
            }
            Text(label)
                .font(.caption2.weight(.medium))
                .foregroundStyle(labelColour)
                .frame(width: 84, alignment: .leading)
        }
        .animation(.easeOut(duration: Echno.Motion.standard), value: score)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Password strength: \(label), \(score) of 5 rules met")
    }
}

#Preview("iPhone — light") {
    RegisterView()
        .environment(SessionController.preview())
        .preferredColorScheme(.light)
}

#Preview("iPhone — dark") {
    RegisterView()
        .environment(SessionController.preview())
        .preferredColorScheme(.dark)
}

// Forces the regular-width layout so the two-up rows are reviewable without an
// iPad in the canvas. For a true iPad rendering, pick one in the device picker.
#Preview("Regular width") {
    RegisterView()
        .environment(SessionController.preview())
        .environment(\.horizontalSizeClass, .regular)
        .preferredColorScheme(.dark)
}
