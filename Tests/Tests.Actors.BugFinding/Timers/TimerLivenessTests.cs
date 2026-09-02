// Copyright (c) Microsoft Corporation.
// Licensed under the MIT License.

using System;
using System.Threading.Tasks;
using Microsoft.Coyote.Actors.Timers;
using Microsoft.Coyote.Logging;
using Microsoft.Coyote.Specifications;
using Xunit;

namespace Microsoft.Coyote.Actors.BugFinding.Tests
{
    public class TimerLivenessTests : BaseActorBugFindingTest
    {
        public TimerLivenessTests(ITestOutputHelper output)
            : base(output)
        {
        }

        private class Client : StateMachine
        {
            [Start]
            [OnEntry(nameof(Initialize))]
            [OnEventDoAction(typeof(TimerElapsedEvent), nameof(HandleTimeout))]
            private class Init : State
            {
            }

            private void Initialize()
            {
                this.StartTimer(TimeSpan.FromMilliseconds(10));
            }

            private void HandleTimeout()
            {
                this.Monitor<LivenessMonitor>(new LivenessMonitor.TimeoutReceivedEvent());
            }
        }

        private class LivenessMonitor : Monitor
        {
            internal class TimeoutReceivedEvent : Event
            {
            }

            [Start]
            [Hot]
            [OnEventGotoState(typeof(TimeoutReceivedEvent), typeof(TimeoutReceived))]
            private class NoTimeoutReceived : State
            {
            }

            [Cold]
            private class TimeoutReceived : State
            {
            }
        }

        [Fact(Timeout = 300000)]
        public async Task TestTimerLiveness()
        {
            this.Test(r =>
            {
                r.RegisterMonitor<LivenessMonitor>();
                r.CreateActor(typeof(Client));
            },
            configuration: this.GetConfiguration().WithMaxSchedulingSteps(300).WithTestingIterations(1000).
                WithLivenessTemperatureThreshold(150).WithTimeoutDelay(1).WithVerbosityEnabled(VerbosityLevel.Info));
        }
    }
}
