import Foundation
import llama

/// A brain that can answer. Implemented by `Brain` (Apple's on-device model) and `LlamaBrain`.
protocol SpeakingBrain: AnyObject {
    /// `note`: a plain line from code after the learner's words (a lesson's steer), or nil.
    func reply(to text: String, note: String?) -> AsyncThrowingStream<String, Error>
    /// Maya said `text` outside a reply (a lesson's closing line): keep it in her history.
    func said(_ text: String)
    /// Her last line (the reply in progress, or the `said` line) was cut off by the learner, who heard
    /// only `heard` (ending in "…" when cut mid-sentence). The history keeps only that. If nothing was
    /// heard, the line is dropped, and for a reply the learner's words that asked for it too: they are
    /// sent again with whatever the learner says next.
    func interrupted(heard: String)
    /// The call turns into `lesson` (nil: back to free talk): her history starts again from that
    /// scene's instructions, with `greeting` as her answer to `opening`. Nothing said before carries over.
    func restart(lesson: Lesson?, name: String, opening: String, greeting: String)
    /// Replies asked for again since the last call to this because they began like an earlier one
    /// (Echo retry), for the practice log; then back to 0.
    func takeEchoRetries() -> Int
    /// The learner started talking, so a reply will be wanted soon: a brain the system may have unloaded gets
    /// ready again (Apple's model). Nothing to do for a brain in the app's own memory.
    func learnerTalking()
}

extension SpeakingBrain {
    func takeEchoRetries() -> Int { 0 }
    func learnerTalking() {}
}

extension Brain {
    func takeEchoRetries() -> Int { echoRetries.take() }
}

extension Brain: SpeakingBrain {}

/// The "Smarter" brain: Qwen3-4B-Instruct-2507 (4-bit GGUF) on the iPhone GPU via llama.cpp.
/// Stronger than Apple's model at staying in role and handling teasing (research notes:
/// ios_model_options.md). Like `Brain`, it starts from a seeded history (instructions, example
/// turns, greeting) and keeps the KV cache between turns, so each reply only processes the new
/// words. All llama.cpp calls run on one serial queue.
final class LlamaBrain: SpeakingBrain, @unchecked Sendable {
    enum Failure: Error { case load, decode }

    private let model: OpaquePointer
    private let ctx: OpaquePointer
    private let vocab: OpaquePointer
    private let sampler: UnsafeMutablePointer<llama_sampler>
    /// Greedy and unpenalised, for `answer` (the recap's corrections must not avoid the learner's words).
    private let plainSampler: UnsafeMutablePointer<llama_sampler>
    private let queue = DispatchQueue(label: "llama")
    private var prefix: String  // instructions + example turns + greeting, in ChatML
    private var turns: [String] = []  // recent turns in ChatML, to rebuild when the context fills
    /// The whole call as (learner, her reply), for a summary of the turns a rebuild drops.
    private var log: [(learner: String, reply: String)] = []
    private let contextSize: Int32
    /// LearnerGoal.brainNote in free talk, kept for restarts back to it.
    private let goal: String?
    /// Where Maya's reply starts. Qwen3 small models think out loud unless given an empty thinking
    /// block (what their chat template does with thinking off).
    private let replyStart: String
    /// Where her last line starts in the KV cache, so an interruption can roll it back: a reply
    /// (after the learner's turn at `userAt`) or a line from `said`.
    private enum LastLine { case reply(userAt: Int, replyAt: Int), said(at: Int) }
    private var lastLine: LastLine?
    /// The first spoken piece's word cap (Brain.cut): Brain.smarterFirstCap for Smarter.
    private let firstCap: Int
    /// Replies asked for again because they began like an earlier one (the practice log's count).
    private let echoRetries = Tally()
    func takeEchoRetries() -> Int { echoRetries.take() }

    /// `contextSize` 2048 and `thinkingModel` for the Basic brain (Qwen3-1.7B) on smaller iPhones;
    /// the defaults are the Smarter brain (Qwen3-4B-Instruct-2507, no thinking mode).
    /// In a `lesson` she plays its scene: lesson instructions, no generic example turns, and the
    /// lesson's opener as `greeting`.
    init(modelPath: String, name: String, goal: String? = nil, greeting: String, lesson: Lesson? = nil, contextSize: Int32 = 4096,
         thinkingModel: Bool = false, firstCap: Int = Brain.firstCap) throws {
        self.contextSize = contextSize
        self.firstCap = firstCap
        self.goal = goal
        replyStart = "<|im_start|>assistant\n" + (thinkingModel ? "<think>\n\n</think>\n\n" : "")
        llama_backend_init()
        var mparams = llama_model_default_params()
        mparams.n_gpu_layers = 99
        guard let m = llama_model_load_from_file(modelPath, mparams) else { throw Failure.load }
        model = m
        var cparams = llama_context_default_params()
        cparams.n_ctx = UInt32(contextSize)
        cparams.n_batch = 512
        guard let c = llama_init_from_model(m, cparams) else { llama_model_free(m); throw Failure.load }
        ctx = c
        vocab = llama_model_get_vocab(m)

        // Repetition, frequency and presence penalties over her last 64 tokens (she reused whole
        // phrases from one reply to the next), then the usual top-k / top-p / temperature.
        sampler = llama_sampler_chain_init(llama_sampler_chain_default_params())
        llama_sampler_chain_add(sampler, llama_sampler_init_penalties(llama_vocab_n_tokens(vocab), 64, 1.1, 0.1, 0.3))
        llama_sampler_chain_add(sampler, llama_sampler_init_top_k(40))
        llama_sampler_chain_add(sampler, llama_sampler_init_top_p(0.9, 1))
        llama_sampler_chain_add(sampler, llama_sampler_init_temp(0.7))
        llama_sampler_chain_add(sampler, llama_sampler_init_dist(UInt32.random(in: 0...UInt32.max)))
        plainSampler = llama_sampler_init_greedy()

        prefix = Self.seed(name: name, goal: goal, lesson: lesson, opening: "Hello!", greeting: greeting)
        try queue.sync { try decode(tokenize(prefix)) }
    }

    /// Instructions, example turns (free talk only) and her opening line as the answer to `opening`.
    private static func seed(name: String, goal: String?, lesson: Lesson?, opening: String, greeting: String) -> String {
        var text = chatml("system", lesson.map {
            Persona.lessonInstructions(name: name, lesson: $0) + "\n" + Persona.safety + " " + Persona.lessonSafety
        } ?? (Persona.instructions(name: name, goal: goal) + "\n" + Persona.safety))
        for (learner, reply) in lesson == nil ? Persona.exampleTurns() : [] {
            text += chatml("user", learner) + chatml("assistant", reply.replacingOccurrences(of: "{name}", with: name))
        }
        return text + chatml("user", opening) + chatml("assistant", greeting)
    }

    /// Clears the KV cache and prefills the new scene on the queue, after any cancelled generation
    /// has stopped, while she speaks the bridge line and opener (a few seconds of audio).
    func restart(lesson: Lesson?, name: String, opening: String, greeting: String) {
        let text = Self.seed(name: name, goal: goal, lesson: lesson, opening: opening, greeting: greeting)
        queue.async {
            let start = Date()
            self.prefix = text
            self.turns = []
            self.log = []
            self.lastLine = nil
            llama_memory_clear(llama_get_memory(self.ctx), true)
            do {
                try self.decode(self.tokenize(text))
                llama_synchronize(self.ctx)  // decode returns before the GPU is done: time the real prefill
                print(String(format: "timing: brain restart %.2f s to prefill %@ (qwen)", Date().timeIntervalSince(start), lesson?.id ?? "free talk"))
            } catch {
                print("brain restart failed: \(error)")
            }
        }
    }

    deinit {
        llama_sampler_free(sampler)
        llama_sampler_free(plainSampler)
        llama_free(ctx)
        llama_model_free(model)
    }

    private static func chatml(_ role: String, _ text: String) -> String {
        "<|im_start|>\(role)\n\(text)<|im_end|>\n"
    }

    func reply(to text: String, note: String? = nil) -> AsyncThrowingStream<String, Error> {
        let userText = Brain.withContext(Brain.cleanSpeech(text)) + (note.map { "\n\n" + $0 } ?? "")
            + (Persona.note(for: text).map { "\n\n" + $0 } ?? "")
        return AsyncThrowingStream { cont in
            let cancelled = CancelFlag()
            cont.onTermination = { _ in cancelled.set() }
            queue.async {
                do {
                    try self.generate(userText: userText, learner: Brain.cleanSpeech(text), gate: PraiseGate(learner: Brain.cleanSpeech(text)),
                                      cancelled: cancelled, into: cont)
                    cont.finish()
                } catch {
                    cont.finish(throwing: error)
                }
            }
        }
    }

    private func generate(userText: String, learner: String, gate: PraiseGate, cancelled: CancelFlag,
                          into cont: AsyncThrowingStream<String, Error>.Continuation) throws {
        var gate = gate
        let askedAt = Date()
        var body = userText
        if position() > Int(contextSize) - 600 {
            // The rebuild keeps only the latest turns: what came before goes in as a short summary.
            try rebuild()
            if let summary = ChatVariety.summary(of: Array(log.dropLast(turns.count / 2))) { body += "\n\n" + summary }
            print("brain: context nearly full, rebuilt from the latest turns (\(log.count) turns so far)")
        }
        var userTurn = Self.chatml("user", body)
        var userAt = position()
        var bytes: [UInt8] = []
        var full = ""
        var said = ""
        var first = true
        var retry = true
        var echo = EchoGate(earlier: [], on: false)
        var tokens = 0, firstAt = askedAt
        defer {  // speed budget (speed_budget.md): prefill = first token, then decode speed
            let rest = Date().timeIntervalSince(firstAt)
            print(String(format: "timing: brain qwen %d tokens after the first in %.2f s (%.1f tok/s), context %d",
                         max(tokens - 1, 0), rest, Double(max(tokens - 1, 0)) / max(rest, 0.001), position()))
        }
        attempt: while true {
            userAt = position()
            try decode(tokenize(userTurn))
            lastLine = .reply(userAt: userAt, replyAt: position())
            try decode(tokenize(replyStart))
            bytes = []
            full = ""
            said = ""
            first = true
            echo = EchoGate(earlier: log.suffix(6).map(\.reply), on: retry)
            for _ in 0..<90 {
                if cancelled.isSet { break }
                let token = llama_sampler_sample(sampler, ctx, -1)
                if tokens == 0 {
                    firstAt = Date()
                    print(String(format: "timing: brain first token %.2f s (qwen, prefill from %d)", firstAt.timeIntervalSince(askedAt), userAt))
                }
                tokens += 1
                if llama_vocab_is_eog(vocab, token) { break }
                try decode([token])
                bytes += piece(token)
                guard let raw = String(bytes: bytes, encoding: .utf8) else { continue }  // wait for a whole character
                full = Brain.spokenOnly(raw)
                if let looped = Brain.firstRepeat(in: full) { full = looped; break }
                // Qwen has no built-in content filter: an unsafe word ends the reply with a change of topic.
                if Brain.unsafe(full) {
                    let away = Safety.sensitive(learner) ? Safety.softLine : Brain.changeTopic
                    full = String(full.prefix(said.count)) + " " + away
                    cont.yield(away)
                    said = full
                    break
                }
                while let cut = Brain.cut(String(full.dropFirst(said.count)), first: first, firstCap: firstCap) {
                    let chunk = String(full.dropFirst(said.count).prefix(cut))
                    said += chunk
                    first = false
                    let clean = chunk.trimmingCharacters(in: .whitespacesAndNewlines)
                    // The reply begins like one of her recent ones: roll it back, unheard, and ask once more.
                    if !clean.isEmpty, echo.echoes(clean), llama_memory_seq_rm(llama_get_memory(ctx), 0, llama_pos(userAt), -1) {
                        retry = false
                        echoRetries.add()
                        print("brain: reply began like an earlier one, asking again")
                        userTurn = Self.chatml("user", body + "\n\n" + Brain.sayNew)
                        continue attempt
                    }
                    if !clean.isEmpty { (echo.pass(clean) ?? [clean]).forEach { gate.pass($0).forEach { cont.yield($0) } } }
                }
            }
            // The last piece (or a one-piece reply) never reached the check above.
            if !cancelled.isSet, echo.echoes(String(full.dropFirst(said.count)).trimmingCharacters(in: .whitespacesAndNewlines)),
               llama_memory_seq_rm(llama_get_memory(ctx), 0, llama_pos(userAt), -1) {
                retry = false
                echoRetries.add()
                print("brain: reply began like an earlier one, asking again")
                userTurn = Self.chatml("user", body + "\n\n" + Brain.sayNew)
                continue attempt
            }
            break
        }
        if !cancelled.isSet {
            if let end = full.lastIndex(where: { ".!?".contains($0) }), full.distance(from: end, to: full.endIndex) > 1,
               full.distance(from: full.startIndex, to: end) >= said.count {
                full = String(full[...end])  // cut off by the length cap: end at a full sentence
            }
            let rest = String(full.dropFirst(said.count)).trimmingCharacters(in: .whitespacesAndNewlines)
            if !rest.isEmpty { (echo.pass(rest) ?? [rest]).forEach { gate.pass($0).forEach { cont.yield($0) } } }
            echo.finish().forEach { gate.pass($0).forEach { cont.yield($0) } }
            gate.finish().forEach { cont.yield($0) }
        }
        try decode(tokenize("<|im_end|>\n"))  // close Maya's turn in the cache
        turns = Array((turns + [userTurn, Self.chatml("assistant", full)]).suffix(8))
        log.append((learner, full))
    }

    func said(_ text: String) {
        let turn = Self.chatml("assistant", text)
        queue.async {
            do {
                if self.position() > Int(self.contextSize) - 600 { try self.rebuild() }
                self.lastLine = .said(at: self.position())
                try self.decode(self.tokenize(turn))
                self.turns = Array((self.turns + [turn]).suffix(8))
            } catch {
                print("couldn't add her line to the history: \(error)")
            }
        }
    }

    /// Like the Mac app's Responder.stop(): the cache is rolled back to the start of her line with
    /// llama_memory_seq_rm and only the heard words are decoded again, so the next reply's context
    /// holds exactly what the learner heard. Runs on the queue, so after `generate` has stopped.
    func interrupted(heard: String) {
        queue.async {
            guard let line = self.lastLine else { return }
            self.lastLine = nil
            let kept = heard.isEmpty ? nil : Self.chatml("assistant", heard)
            let from: Int
            switch line {
            case .said(let at):
                from = at
                if !self.turns.isEmpty { self.turns.removeLast() }
            case .reply(let userAt, let replyAt):
                from = kept == nil ? userAt : replyAt
                self.turns.removeLast(min(kept == nil ? 2 : 1, self.turns.count))
                if let last = self.log.popLast(), kept != nil { self.log.append((last.learner, heard)) }
            }
            if let kept { self.turns.append(kept) }
            do {
                if llama_memory_seq_rm(llama_get_memory(self.ctx), 0, llama_pos(from), -1) {
                    if let kept { try self.decode(self.tokenize(kept)) }
                } else {
                    try self.rebuild()  // couldn't cut the cache: rebuild it from the corrected turns
                }
            } catch {
                print("couldn't cut her line in the history: \(error)")
            }
        }
    }

    /// One answer to a separate question (the lesson recap) after the call, from a clean context:
    /// the call's history is dropped, which is fine because every call builds a new LlamaBrain.
    /// `grammar` (GBNF, root "root"): greedy within it (LessonJudge.recapGrammar, off by default); nil if it
    /// doesn't parse.
    func answer(system: String, user: String, maxTokens: Int = 160, grammar: String? = nil) async -> String? {
        let text = Self.chatml("system", system) + Self.chatml("user", user) + replyStart
        return await withCheckedContinuation { cont in
            queue.async {
                var sampler = self.plainSampler
                var chain: UnsafeMutablePointer<llama_sampler>?
                if let grammar {
                    guard let rules = llama_sampler_init_grammar(self.vocab, grammar, "root"),
                          let c = llama_sampler_chain_init(llama_sampler_chain_default_params()) else {
                        print("brain: the answer's grammar didn't parse")
                        cont.resume(returning: nil)
                        return
                    }
                    llama_sampler_chain_add(c, rules)
                    llama_sampler_chain_add(c, llama_sampler_init_greedy())
                    chain = c
                    sampler = c
                }
                defer { if let chain { llama_sampler_free(chain) } }
                llama_memory_clear(llama_get_memory(self.ctx), true)
                self.turns = []
                self.log = []
                self.lastLine = nil
                var bytes: [UInt8] = []
                do {
                    try self.decode(self.tokenize(text))
                    for _ in 0..<maxTokens {
                        let token = llama_sampler_sample(sampler, self.ctx, -1)
                        if llama_vocab_is_eog(self.vocab, token) { break }
                        try self.decode([token])
                        bytes += self.piece(token)
                    }
                } catch {
                    cont.resume(returning: nil)
                    return
                }
                cont.resume(returning: String(decoding: bytes, as: UTF8.self))
            }
        }
    }

    /// The context is nearly full: start again from the seeded history plus the latest turns.
    private func rebuild() throws {
        llama_memory_clear(llama_get_memory(ctx), true)
        try decode(tokenize(prefix + turns.joined()))
    }

    private func position() -> Int { Int(llama_memory_seq_pos_max(llama_get_memory(ctx), 0)) + 1 }

    private func tokenize(_ text: String) -> [llama_token] {
        let capacity = Int32(text.utf8.count) + 16
        var tokens = [llama_token](repeating: 0, count: Int(capacity))
        let n = llama_tokenize(vocab, text, Int32(text.utf8.count), &tokens, capacity, false, true)
        return Array(tokens.prefix(Int(max(n, 0))))
    }

    private func decode(_ tokens: [llama_token]) throws {
        var start = 0
        while start < tokens.count {
            var chunk = Array(tokens[start..<min(start + 512, tokens.count)])
            let status = chunk.withUnsafeMutableBufferPointer { buf in
                llama_decode(ctx, llama_batch_get_one(buf.baseAddress, Int32(buf.count)))
            }
            if status != 0 { throw Failure.decode }
            start += chunk.count
        }
    }

    private func piece(_ token: llama_token) -> [UInt8] {
        var buf = [CChar](repeating: 0, count: 64)
        let n = llama_token_to_piece(vocab, token, &buf, 64, 0, false)
        return buf.prefix(Int(max(n, 0))).map { UInt8(bitPattern: $0) }
    }
}

private final class CancelFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var value = false
    func set() { lock.withLock { value = true } }
    var isSet: Bool { lock.withLock { value } }
}
