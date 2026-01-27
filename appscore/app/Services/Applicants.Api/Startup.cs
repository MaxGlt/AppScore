using System;
using System.Net;
using System.Threading;
using System.Threading.Tasks;
using Applicants.Api.Messaging.Consumers;
using MassTransit.Util;
using Microsoft.AspNetCore.Builder;
using Microsoft.AspNetCore.Hosting;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.DependencyInjection;
using Applicants.Api.Services;
using Autofac;
using Autofac.Extensions.DependencyInjection;
using MassTransit;

namespace Applicants.Api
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
            services.AddScoped<IApplicantRepository>(c => new ApplicantRepository(Configuration["ConnectionString"]));

            var builder = new ContainerBuilder();
            builder.RegisterType<ApplicantAppliedEventConsumer>();

            builder.Register(context =>
            {
                var busControl = Bus.Factory.CreateUsingRabbitMq(cfg =>
                {
                    var host = cfg.Host(new Uri($"rabbitmq://{Configuration["HostRabbitmq"]}/"), h =>
                    {
                        h.Username("guest");
                        h.Password("guest");
                    });

                    cfg.ReceiveEndpoint(host, "dotnetgigs" + Guid.NewGuid().ToString(), e =>
                    {
                        e.LoadFrom(context);
                    });
                });
                return busControl;
            })
            .SingleInstance()
            .As<IBusControl>()
            .As<IBus>();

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
