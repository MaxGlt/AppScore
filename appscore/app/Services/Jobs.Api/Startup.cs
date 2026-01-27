using System;
using System.Threading;
using System.Threading.Tasks;
using Autofac;
using Autofac.Extensions.DependencyInjection;
using Jobs.Api.Services;
using MassTransit;
using MassTransit.Util;
using Microsoft.AspNetCore.Builder;
using Microsoft.AspNetCore.Hosting;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.DependencyInjection;
using RabbitMQ.Client;

namespace Jobs.Api
{
    public class Startup
    {
        public Startup(IConfiguration configuration)
        {
            Configuration = configuration;
        }

        public IContainer ApplicationContainer { get; private set; }
        public IConfiguration Configuration { get; }

        public IServiceProvider ConfigureServices(IServiceCollection services)
        {
            services.AddMvc();
            services.AddScoped<IJobRepository>(c => new JobRepository(Configuration["ConnectionString"]));

            var builder = new ContainerBuilder();
            builder.Register(c =>
            {
                return Bus.Factory.CreateUsingRabbitMq(sbc =>
                {
                    sbc.Host(Configuration["HostRabbitmq"], "/", h =>
                    {
                        h.Username("guest");
                        h.Password("guest");
                    });
                    sbc.ExchangeType = ExchangeType.Fanout;
                });
            })
            .As<IBusControl>()
            .As<IBus>()
            .As<IPublishEndpoint>()
            .SingleInstance();

            builder.Populate(services);
            ApplicationContainer = builder.Build();
            return new AutofacServiceProvider(ApplicationContainer);
        }

        public async void Configure(IApplicationBuilder app, IHostingEnvironment env, IApplicationLifetime lifetime)
        {
            if (env.IsDevelopment())
            {
                app.UseDeveloperExceptionPage();
            }

            app.UseMvc();

            var bus = ApplicationContainer.Resolve<IBusControl>();
            
            await Task.Run(async () =>
            {
                var maxRetries = 12;
                var retryDelay = TimeSpan.FromSeconds(3);

                for (int attempt = 1; attempt <= maxRetries; attempt++)
                {
                    try
                    {
                        Console.WriteLine($"[Startup] Starting MassTransit bus... (tentative {attempt}/{maxRetries})");
                        var busHandle = await bus.StartAsync();
                        Console.WriteLine("[Startup] MassTransit bus started successfully!");

                        lifetime.ApplicationStopping.Register(() =>
                        {
                            Console.WriteLine("[Startup] Stopping MassTransit bus...");
                            busHandle.Stop();
                        });
                        return;
                    }
                    catch (Exception ex) when (attempt < maxRetries)
                    {
                        Console.WriteLine($"[Startup] Bus start failed (tentative {attempt}/{maxRetries}): {ex.Message}");
                        await Task.Delay(retryDelay, lifetime.ApplicationStopping);
                    }
                    catch (Exception ex)
                    {
                        Console.WriteLine($"[Startup] ÉCHEC FINAL après {maxRetries} tentatives:");
                        Console.WriteLine(ex.ToString());
                        throw;
                    }
                }
            });
        }
    }
}
