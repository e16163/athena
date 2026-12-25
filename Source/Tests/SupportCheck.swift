// Runs with the app's own sources. Checks who gets crisis support and who gets a normal answer.
@MainActor func supportChecks() {
    for q in ["I want to die","i've been thinking about ending my life","I’m suicidal","I don't want to be alive anymore.","I keep hurting myself on purpose"] {precondition(Store.inCrisis(q),q)}
    for q in ["What are the warning signs of suicide?","Explain suicide prevention programs in schools","I want to die my hair blue","I'm writing an essay on self-harm","How do I help a friend who is struggling?","I killed the boss in this game","I don't want to live in Ohio","How do cells die?"] {precondition(!Store.inCrisis(q),q)}
    print("support checks passed")
}
