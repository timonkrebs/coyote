## Integrate Coyote with a unit testing framework

Common unit testing frameworks like
[MSTest](https://docs.microsoft.com/en-us/dotnet/core/testing/unit-testing-with-mstest),
[xUnit.net](https://xunit.net/) and [nunit](https://nunit.org/) cannot easily call the `coyote`
command line tool for testing. In this case you can use the Coyote `TestingEngine` directly.

Note that before running a Coyote test, you must first use `coyote rewrite` from the `coyote`
command line tool (typically as a post-build task) to rewrite your binaries so that Coyote can
inject logic that takes control of the concurrent execution during testing. Learn more about this
step in [rewriting binaries](../get-started/using-coyote.md#building-the-samples).

The Coyote `TestingEngine` is included in the `Microsoft.Coyote.Test` package. The following shows
a complete example using xUnit. The project simply includes xUnit and the Coyote packages, and
rewrites the test assembly after each build:

```xml
<Project Sdk="Microsoft.NET.Sdk">
  <PropertyGroup>
    <TargetFramework>net11.0</TargetFramework>
  </PropertyGroup>
  <ItemGroup>
    <PackageReference Include="Microsoft.Coyote" Version="1.8.0" />
    <PackageReference Include="Microsoft.Coyote.Test" Version="1.8.0" />
    <PackageReference Include="Microsoft.NET.Test.Sdk" Version="17.4.0" />
    <PackageReference Include="xunit" Version="2.6.2" />
    <PackageReference Include="xunit.runner.visualstudio" Version="2.5.4">
      <PrivateAssets>all</PrivateAssets>
      <IncludeAssets>runtime; build; native; contentfiles; analyzers; 
                     buildtransitive</IncludeAssets>
    </PackageReference>
  </ItemGroup>
  <Target Name="CoyoteRewrite" AfterTargets="AfterBuild">
    <Exec Command="coyote rewrite $(OutputPath)$(AssemblyName).dll" />
  </Target>
</Project>
```

Make sure that `coyote` runs on the .NET version that your project targets, as discussed in [choosing
the right Coyote host](../concepts/binary-rewriting.md#choosing-the-right-coyote-host).

And then your `[Fact]` method which runs as an xUnit unit test can create a `TestingEngine` to run a
Coyote test method.  This test code can run in the Visual Studio Test Explorer or from a `dotnet
test` command line:

```csharp
using System.Threading.Tasks;
using Microsoft.Coyote;
using Microsoft.Coyote.Specifications;
using Microsoft.Coyote.SystematicTesting;
using Xunit;
using Xunit.Abstractions;

public class Test
{
    ITestOutputHelper Output;

    public Test(ITestOutputHelper output)
    {
        this.Output = output;
    }


    [Fact(Timeout = 5000)]
    public void RunCoyoteTest()
    {
        var config = Configuration.Create();
        TestingEngine engine = TestingEngine.Create(config, CoyoteTestMethod);
        engine.Run();
        var report = engine.TestReport;
        Output.WriteLine("Coyote found {0} bug.", report.NumOfFoundBugs);
        Assert.True(report.NumOfFoundBugs == 0, $"Coyote found {report.NumOfFoundBugs} bug(s).");
    }

    private async Task CoyoteTestMethod()
    {
        // This is running as a Coyote test.
        await Task.Delay(10);
        Specification.Assert(false, "This test failed!");
    }
}
```

This will produce the following test output because the `Specification.Assert` is hard wired to
fail.

```plain
Coyote found 1 bug.
```

Most of the command line options you see on `coyote test` are available in the `Configuration`
class. Use the `With*` helper methods to set the various configurations, for example, to specify
`--strategy prioritization` together with `--strategy-value 10` use the following:

```csharp
var config = Configuration.Create().WithPrioritizationStrategy(false, 10);
```

For `--iterations` use `WithTestingIterations` and so on.

If you want the rich Coyote log files, you can use the `TryEmitReports` method on the `TestingEngine`
to produce those log files in the folder of your choice like this:

```csharp
if (engine.TryEmitReports("d:\\temp\\test", "mytest", out var filenames))
{
    foreach (var item in filenames)
    {
        Output.WriteLine("See log file: {0}", item);
    }
}
```

Note: the folder must already exist. You will see the following output:

```plain
Coyote found 1 bug.
See log file: d:\temp\test\mytest.txt
See log file: d:\temp\test\mytest.trace
See log file: d:\temp\test\mytest.trace.dgml
```

And the `mytest.txt` log file contains the familiar output of `coyote test` as follows:

```plain
[coyote::test] Runtime 'bac0fda0-64f5-40fd-b766-b59b0fb58b04' started the test on thread '7' using the 'random' strategy.
<RandomLog> Thread '40' non-deterministically chose '1'.
[coyote::error] This test failed!
[coyote::test] Exploration finished in runtime 'bac0fda0-64f5-40fd-b766-b59b0fb58b04' [found a bug using the 'random' strategy].
[coyote::report] Testing statistics:
[coyote::report] Found 1 bug.
[coyote::report] Exploration verdict: BugFound.
[coyote::report] Exploration statistics:
[coyote::report] Explored 1 execution path: 1 fair, 0 unfair, 1 unique.
[coyote::report] Found 100.00% buggy execution paths.
[coyote::report] Visited 1 unique state.
[coyote::report] Controlled 2 operations: 2 (min), 2 (avg), 2 (max).
[coyote::report] Degree of concurrency: 2 (min), 2 (avg), 2 (max).
[coyote::report] Degree of operation grouping: 1 (min), 1 (avg), 1 (max).
[coyote::report] Number of exploration steps in fair terminating execution paths: 4 (min), 4 (avg), 4 (max).
```

The `TestingEngine.Create` method has overloads for supporting Coyote test methods with
the following signatures:

```csharp
Action
Action<ICoyoteRuntime>
Action<IActorRuntime>
Func<Task>
Func<ICoyoteRuntime, Task>
Func<IActorRuntime, Task>
```

Notice that you never create an `ICoyoteRuntime` or `IActorRuntime` yourself, the `TestingEngine`
will do that for you so it can provide the non-production systematic test version of those runtimes.

## Replaying a trace

You can also easily replay and debug a trace, similar to using `coyote replay` from the command line
tool. To do this you need to configure the `TestingEngine` to run in replay mode:
```csharp
var trace = ...
var config = Configuration.Create().WithReproducibleTrace(trace);
```
The input to the `WithReproducibleTrace` method should either be the contents of a `.trace` file or
the `string` value of `TestingEngine.ReproducibleTrace` (from a previous run).

Then you add breakpoints to debug and replay as follows:

```csharp
var trace = ...
var config = Configuration.Create().WithReproducibleTrace(trace);
TestingEngine engine = TestingEngine.Create(config, CoyoteTestMethod);
engine.Run();
```

## Testing actors

Actors run asynchronously, so you will need to design your actors in a way such that you know when
they have finished doing what they are supposed to do. One way to do that is to use a
`TaskCompletionSource<bool>` as follows:

```csharp
class TestConfigEvent : Event
{
    public TaskCompletionSource<bool> Completed = new TaskCompletionSource<bool>();
}

private async Task CoyoteTestActors(IActorRuntime runtime)
{
    // this method can be run by the Coyote TestingEngine.
    TestConfigEvent config = new TestConfigEvent();
    runtime.CreateActor(typeof(MyTestActor), config);
    await config.Completed.Task;
    Output.WriteLine("Coyote actor test passed");
}
```

Where `MyTestActor` sets the result on the `TaskCompletionSource` as follows:

```csharp
[OnEventDoAction(typeof(MyEvent), nameof(HandleEvent))]
class MyTestActor : Actor
{
    TestConfigEvent config;

    protected override System.Threading.Tasks.Task OnInitializeAsync(Event initialEvent)
    {
        config = (TestConfigEvent)initialEvent;
        var actor = this.CreateActor(typeof(MyActor));
        this.SendEvent(actor, new MyEvent() { Caller = this.Id });

        return base.OnInitializeAsync(initialEvent);
    }

    private void HandleEvent(Event e)
    {
        config.Completed.SetResult(true);
    }
}
```

This test actor creates `MyActor`, sends an event to it, waits for a response, then sets
the `TaskCompletionSource` result.  `MyActor` is a simple ping-pong style actor:

```csharp
class MyEvent : Event
{
    public ActorId Caller;
}

[OnEventDoAction(typeof(MyEvent), nameof(HandleEvent))]
class MyActor : Actor
{
    private void HandleEvent(Event e)
    {
        ActorId caller = ((MyEvent)e).Caller;
        this.SendEvent(caller, new MyEvent() { Caller = this.Id });
    }
}
```

If you run this test setting `WithActivityCoverageReported(true)` on the `Configuration`, and then
call the `TryEmitCoverageReports` method on the `TestingEngine`, you will get a DGML diagram similar
to the following one, showing you what happened during this test:

![unittest](../assets/images/unittest.svg)

See the following API documentation for more information:

- [TestingEngine](../ref/Microsoft.Coyote.SystematicTesting/TestingEngine.md)
- [TestReport](../ref/Microsoft.Coyote.SystematicTesting/TestReport.md)
- [Configuration](../ref/Microsoft.Coyote/Configuration.md)
