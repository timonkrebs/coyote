// Copyright (c) Microsoft Corporation.
// Licensed under the MIT License.

using System.Text;
using Xunit;

namespace Microsoft.Coyote.Tests.Common
{
    /// <summary>
    /// Holds the output of a test until its result is known. xUnit v3 serializes the output of each
    /// test to the test runner process, which for the exploration logs can take longer than the test.
    /// </summary>
    internal sealed class DeferredTestOutput : ITestOutputHelper
    {
        /// <summary>
        /// The xUnit output that receives the text when it is released.
        /// </summary>
        private readonly ITestOutputHelper Target;

        /// <summary>
        /// The text written so far. Also synchronizes access to itself.
        /// </summary>
        private readonly StringBuilder Buffer;

        /// <inheritdoc/>
        public string Output
        {
            get
            {
                lock (this.Buffer)
                {
                    return this.Buffer.ToString();
                }
            }
        }

        /// <summary>
        /// Initializes a new instance of the <see cref="DeferredTestOutput"/> class.
        /// </summary>
        internal DeferredTestOutput(ITestOutputHelper target)
        {
            this.Target = target;
            this.Buffer = new StringBuilder();
        }

        /// <inheritdoc/>
        public void Write(string message)
        {
            lock (this.Buffer)
            {
                this.Buffer.Append(message);
            }
        }

        /// <inheritdoc/>
        public void Write(string format, params object[] args) => this.Write(string.Format(format, args));

        /// <inheritdoc/>
        public void WriteLine(string message)
        {
            lock (this.Buffer)
            {
                this.Buffer.AppendLine(message);
            }
        }

        /// <inheritdoc/>
        public void WriteLine(string format, params object[] args) => this.WriteLine(string.Format(format, args));

        /// <summary>
        /// Sends the text written so far to xUnit.
        /// </summary>
        internal void Release()
        {
            lock (this.Buffer)
            {
                if (this.Buffer.Length > 0)
                {
                    this.Target.Write(this.Buffer.ToString());
                    this.Buffer.Clear();
                }
            }
        }
    }
}
