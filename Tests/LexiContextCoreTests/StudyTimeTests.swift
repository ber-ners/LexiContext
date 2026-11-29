import Foundation
import Testing
@testable import LexiContextCore

@Suite("Study Time Engine Tests")
struct StudyTimeTests {
  @Test func studyTimeEngineComprehensive() throws {
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = TimeZone(secondsFromGMT: 0)!

    // 1. 跨零点日历切片测试：23:50:00 -> 次日 00:15:00（1500 秒拆为 600 + 900）
    let start = cal.date(from: DateComponents(year: 2026, month: 6, day: 1, hour: 23, minute: 50, second: 0))!
    let end = cal.date(from: DateComponents(year: 2026, month: 6, day: 2, hour: 0, minute: 15, second: 0))!
    let slices = StudyTimeEngine.splitByCalendarDay(start: start, end: end, calendar: cal)
    #expect(slices.count == 2, "Cross-midnight split should yield 2 slices")
    #expect(slices[0].durationSeconds == 600, "Day 1 slice seconds")
    #expect(slices[1].durationSeconds == 900, "Day 2 slice seconds")

    // 2. 应用内自动计时状态机：检查点、无操作暂停、TTS 保持与复习耗时去重
    var acc = InAppStudyAccumulator(idleThresholdSeconds: 90, minimumFlushSeconds: 5, checkpointIntervalSeconds: 30, maxSingleStepSeconds: 20)
    acc.isEnabled = true
    acc.isWindowActive = true
    acc.isScreenAwake = true
    acc.setActiveSection("原句复习")

    let t0 = Date(timeIntervalSince1970: 1_750_000_000)
    #expect(acc.tick(now: t0, idleSeconds: 0, isSpeaking: false, calendar: cal) == nil)
    #expect(acc.isActivelyRecording)

    // 推进 15 秒
    #expect(acc.tick(now: t0.addingTimeInterval(15), idleSeconds: 2, isSpeaking: false, calendar: cal) == nil)
    #expect(acc.unpersistedSeconds == 15)

    // 抵扣 6 秒单卡复习耗时，防止与 ReviewLog.durationMs 重复统计
    acc.creditReviewDurationMs(6_000)
    #expect(acc.unpersistedSeconds == 9)

    // 无操作达到 90 秒但正在 TTS 朗读：继续保持计时
    #expect(acc.tick(now: t0.addingTimeInterval(25), idleSeconds: 95, isSpeaking: true, calendar: cal) == nil)
    #expect(!(acc.isPausedForIdle))
    #expect(acc.unpersistedSeconds == 19)

    // 再推进 12 秒 -> 达到 31 秒 >= 30s 检查点，触发增量落盘
    let cp = acc.tick(now: t0.addingTimeInterval(37), idleSeconds: 1, isSpeaking: false, calendar: cal)
    #expect(cp != nil, "Checkpoint should trigger at >= 30s")
    #expect(cp?.slices.reduce(0) { $0 + $1.durationSeconds } == 31)
    #expect(acc.unpersistedSeconds == 0)

    // 停止朗读且无操作 >= 90 秒：进入待机暂停，不累加挂机时长
    #expect(acc.tick(now: t0.addingTimeInterval(130), idleSeconds: 93, isSpeaking: false, calendar: cal) == nil)
    #expect(acc.isPausedForIdle)
    #expect(acc.unpersistedSeconds == 0)

    // 恢复操作后重新推进 8 秒并结算
    #expect(acc.tick(now: t0.addingTimeInterval(131), idleSeconds: 0, isSpeaking: false, calendar: cal) == nil)
    #expect(!(acc.isPausedForIdle))
    let flushed = acc.flushAndReset(at: t0.addingTimeInterval(139), forceMinimum: true, calendar: cal)
    #expect(flushed?.slices.reduce(0) { $0 + $1.durationSeconds } == 8)

    // 2b. 单卡复习耗时超过 30s 检查点时，应返回需从已落盘切片扣减的溢出秒数；且待机跨零点不漂移
    var crossAcc = InAppStudyAccumulator(idleThresholdSeconds: 90, minimumFlushSeconds: 5, checkpointIntervalSeconds: 30, maxSingleStepSeconds: 20)
    crossAcc.isEnabled = true
    crossAcc.isWindowActive = true
    crossAcc.isScreenAwake = true
    crossAcc.setActiveSection("原句复习")

    let day1Late = cal.date(from: DateComponents(year: 2026, month: 6, day: 1, hour: 23, minute: 59, second: 40))!
    #expect(crossAcc.tick(now: day1Late, idleSeconds: 0, isSpeaking: false, calendar: cal) == nil)
    // 23:59:40 -> 23:59:55 推进 15 秒后进入待机暂停：应先结算并归属到 6 月 1 日
    #expect(crossAcc.tick(now: day1Late.addingTimeInterval(15), idleSeconds: 0, isSpeaking: false, calendar: cal) == nil)
    let idleFlushed = crossAcc.tick(now: day1Late.addingTimeInterval(105), idleSeconds: 90, isSpeaking: false, calendar: cal)
    #expect(idleFlushed?.slices.count == 1)
    #expect(idleFlushed?.slices.first?.dayStart == cal.startOfDay(for: day1Late))
    #expect(idleFlushed?.slices.first?.durationSeconds == 15)

    // 次日 02:00:00 恢复并连续推进 35 秒（触发 30s 检查点，留 5s 未落盘）
    let day2Morning = cal.date(from: DateComponents(year: 2026, month: 6, day: 2, hour: 2, minute: 0, second: 0))!
    #expect(crossAcc.tick(now: day2Morning, idleSeconds: 0, isSpeaking: false, calendar: cal) == nil)
    #expect(crossAcc.tick(now: day2Morning.addingTimeInterval(15), idleSeconds: 0, isSpeaking: false, calendar: cal) == nil)
    let day2CP = crossAcc.tick(now: day2Morning.addingTimeInterval(30), idleSeconds: 0, isSpeaking: false, calendar: cal)
    #expect(day2CP?.slices.first?.dayStart == cal.startOfDay(for: day2Morning))
    #expect(day2CP?.slices.first?.durationSeconds == 30)
    #expect(crossAcc.tick(now: day2Morning.addingTimeInterval(35), idleSeconds: 0, isSpeaking: false, calendar: cal) == nil)

    // 提交 40 秒单卡复习耗时：先抵扣 5s 未落盘，再返回 35s（30s+15s 中本次会话已落盘的 35s）供持久化扣减
    let overflowDeduct = crossAcc.creditReviewDurationMs(40_000)
    #expect(overflowDeduct == 35)
    #expect(crossAcc.unpersistedSeconds == 0)

    // 3. 外部划词静默阅读脉冲拼接测试
    var pulse = ReadingPulseAccumulator(baselineCreditSeconds: 45, maxStitchGapSeconds: 300, maxSessionDurationSeconds: 2700)
    #expect(pulse.recordPulse(at: t0, sourceApp: "Safari", calendar: cal) == nil)
    #expect(pulse.pendingSeconds == 45)
    // 2 分钟后再捕获一次：自动拼接 +120s
    #expect(pulse.recordPulse(at: t0.addingTimeInterval(120), sourceApp: "Safari", calendar: cal) == nil)
    #expect(pulse.pendingSeconds == 165)
    // 超时未操作 (>300s)：自动结算
    let timedOut = pulse.flushIfTimedOut(at: t0.addingTimeInterval(450), calendar: cal)
    #expect(timedOut?.slices.reduce(0) { $0 + $1.durationSeconds } == 165)
    #expect(!(pulse.isActive))
  }
}
